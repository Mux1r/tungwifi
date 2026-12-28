#Requires -Version 5.1
# 控制面板共用的部分：路徑、設定讀寫、狀態偵測、啟動停止監控、打卡記錄。不含任何畫面
# 載入前要先設好 $script:Dir（程式資料夾）

$script:MonitorScript = Join-Path $script:Dir "wifi-monitor.ps1"
$script:LoginScript   = Join-Path $script:Dir "wifi-login.ps1"
$script:CheckinScript = Join-Path $script:Dir "punch\auto-checkin-v2.ps1"
$script:UpdateScript  = Join-Path $script:Dir "update.ps1"
$script:LogFile       = Join-Path $script:Dir "wifi-monitor.log"
$script:SettingsFile  = Join-Path $script:Dir "settings.ps1"   # 個人設定，不進 GitHub、自動更新不會蓋掉
$script:PunchLogDir   = Join-Path $script:Dir "data\punch-logs"
$script:VersionFile   = Join-Path $script:Dir "data\version.txt"

$script:TaskSvc = New-Object -ComObject Schedule.Service
$script:TaskSvc.Connect()

$MonitorTask = "WiFi-AutoLogin-Monitor"
$PunchTasks  = "PunchIn-Booked", "PunchOut-Booked"   # nightly-book.ps1 每晚建的預約

function Read-Param([string]$File, [string]$VarName) {
    foreach ($line in (Get-Content $File -ErrorAction SilentlyContinue)) {
        $p = '^\s*\$' + [regex]::Escape($VarName) + '\s*=\s*(.+)$'
        if ($line -match $p) {
            $v = $Matches[1] -replace '\s*#.*$', ''
            return $v.Trim().Trim('"').Trim("'").Trim()
        }
    }
    return ""
}

function Write-Param([string]$File, [string]$VarName, [string]$Value) {
    $content = [System.IO.File]::ReadAllText($File, [System.Text.Encoding]::UTF8)
    $repl    = if ($Value -match '^\d+$') { "`$$VarName = $Value" }
               else                        { "`$$VarName = `"$Value`"" }
    $pattern    = '(?m)^\s*\$' + [regex]::Escape($VarName) + '\s*=\s*[^\r\n]+'
    $newContent = [regex]::Replace($content, $pattern, $repl)
    [System.IO.File]::WriteAllText($File, $newContent, [System.Text.Encoding]::UTF8)
}

# 個人設定優先，沒設過就用 wifi-monitor.ps1 裡的預設值
function Read-Setting([string]$Name) {
    $v = Read-Param $script:SettingsFile $Name
    if ($v -eq '') { $v = Read-Param $script:MonitorScript $Name }
    $v
}
# 只寫進 settings.ps1：有這一行就改，沒有就加在最後
function Write-Setting([string]$Name, [string]$Value) {
    if (-not (Test-Path $script:SettingsFile)) {
        [IO.File]::WriteAllText($script:SettingsFile,
            "# 個人設定（控制面板寫入）。只存在這台電腦，不進 GitHub，自動更新也不會蓋掉。`r`n", (New-Object Text.UTF8Encoding $true))
    }
    if ((Get-Content $script:SettingsFile -Encoding UTF8) -match ('^\s*\$' + [regex]::Escape($Name) + '\s*=')) {
        Write-Param $script:SettingsFile $Name $Value
    } else {
        $line = if ($Value -match '^\d+$') { "`$$Name = $Value" } else { "`$$Name = `"$Value`"" }
        [IO.File]::AppendAllText($script:SettingsFile, "$line`r`n", (New-Object Text.UTF8Encoding $false))
    }
}

$script:SSID   = Read-Setting "SSID"
$script:Repo   = Read-Param $script:UpdateScript "Repo"     # 跟 update.ps1 用同一個來源，不另外寫死
$script:Branch = Read-Param $script:UpdateScript "Branch"

# ══════════════════════════════════════════════════════════════
# 狀態偵測（不靠 CommandLine，提權程序也偵測得到）
# ══════════════════════════════════════════════════════════════

function Test-MonitorRunning {
    # 監控腳本啟動時會持有此 mutex；開得到就代表在跑（無論權限）
    try {
        $m = [System.Threading.Mutex]::OpenExisting("Global\WifiMonitor_guest_tung")
        $m.Dispose(); return $true
    } catch { return $false }
}

function Get-WifiConnected {
    # ponytail: Get-NetConnectionProfile 不需定位權限；netsh 需要
    # 同一個 SSID 連過幾次後，Windows 會把網路設定檔改名成「guest_tung 4」這種帶編號的，後面有「空格＋數字」也算
    if ((Get-NetConnectionProfile -ErrorAction SilentlyContinue).Name -match "^$([regex]::Escape($script:SSID))( \d+)?$") { return $true }
    # 查不到時再問 netsh：NlaSvc 服務停掉時上面永遠是空的（2026-12-19）；沒定位權限的電腦 netsh 拿不到 SSID，就照舊顯示沒連
    return [regex]::Match(((netsh wlan show interfaces) -join "`n"), "(?m)^\s*SSID\s*:\s*(.+?)\s*$").Groups[1].Value -eq $script:SSID
}

function Get-TaskRow([string]$Name) {
    # 用 COM 查：Get-ScheduledTask + Get-ScheduledTaskInfo 一張要 1.5 秒，而且跑在畫面執行緒上會卡住視窗
    try { $t = $script:TaskSvc.GetFolder("\").GetTask($Name) } catch { return $null }
    $next = $t.NextRunTime
    if ($next.Year -lt 2000) { $next = $null }   # 沒有下次執行時 COM 回 1899-12-30
    return [pscustomobject]@{ Enabled = $t.Enabled; Next = $next }
}

function Test-ProcRunning([string]$Pattern) {
    [bool](Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -match $Pattern })
}

# ══════════════════════════════════════════════════════════════
# 啟動 / 停止（優先走排程工作，權限由工作排程器處理）
# ══════════════════════════════════════════════════════════════

function Start-MonitorNow {
    try { Start-ScheduledTask -TaskName $MonitorTask -ErrorAction Stop }
    catch {
        Start-Process powershell.exe -WindowStyle Hidden `
            -ArgumentList "-ExecutionPolicy Bypass -NonInteractive -File `"$script:MonitorScript`""
    }
}

function Stop-MonitorNow {
    try { Stop-ScheduledTask -TaskName $MonitorTask -ErrorAction SilentlyContinue } catch {}
    # 非排程啟動、與本面板同權限的實例
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -match 'wifi-monitor\.ps1' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}

# 面板平常用一般權限開（開管理員的話，它開出來的打卡 Chrome 也是管理員，早上自動打卡關不掉）。
# 少數要管理員的動作才用這個：跳 UAC 跑一小段指令並等它結束；使用者按「否」回傳 $false
function Invoke-Elevated([string]$Command) {
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($Command))   # 用 EncodedCommand 免得引號被吃掉
    try {
        Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -Wait -ErrorAction Stop `
            -ArgumentList "-NoProfile -ExecutionPolicy Bypass -NonInteractive -EncodedCommand $enc"
        return $true
    } catch { return $false }
}

# 打卡記錄：從 data\punch-logs\<年月>.log 拆出每一次打卡
# 每次打卡是 auto-checkin-v2.ps1 的一段 transcript，開頭是「Start time: yyyyMMddHHmmss」，
# 結果看最後一行「RESULT: OK/FAIL/DRYRUN」；截圖檔名是截圖當下的時間，落在這段開始後 12 分鐘內就算這次的
function Get-PunchRuns([int]$Days = 60) {
    if (-not (Test-Path $script:PunchLogDir)) { return @() }
    $since = (Get-Date).AddDays(-$Days)
    $pngs  = @(Get-ChildItem "$script:PunchLogDir\*.png" -ErrorAction SilentlyContinue | ForEach-Object {
        $t = [datetime]::MinValue
        if ([datetime]::TryParseExact($_.BaseName, 'yyyyMMdd-HHmmss', $null, 'None', [ref]$t)) {
            [pscustomobject]@{ Time = $t; Path = $_.FullName }
        }
    })
    $runs = foreach ($f in (Get-ChildItem "$script:PunchLogDir\*.log" -ErrorAction SilentlyContinue |
                            Where-Object { $_.LastWriteTime -ge $since })) {
        $text  = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)
        $parts = [regex]::Split($text, '(?m)^Start time: (\d{14})\s*$')
        for ($i = 1; $i + 1 -lt $parts.Count; $i += 2) {
            $start = [datetime]::ParseExact($parts[$i], 'yyyyMMddHHmmss', $null)
            if ($start -lt $since) { continue }
            $body  = $parts[$i + 1]
            if ($body -notmatch '自動打卡系統') { continue }   # 不是打卡腳本留下的 transcript
            $lines = @($body -split "`r?`n" | Where-Object { $_.Trim() -and $_ -notmatch '^\*{5,}|^(Username|RunAs User|Configuration Name|Machine|Host Application|Process ID|PSVersion|PSEdition|PSCompatibleVersions|BuildVersion|CLRVersion|WSManStackVersion|PSRemotingProtocolVersion|SerializationVersion|End time|Windows PowerShell transcript)' })
            $res   = @($lines | Where-Object { $_ -match 'RESULT: ' }) | Select-Object -Last 1
            $kind = 'unknown'; $info = '沒有跑完（中途被關掉或電腦睡著）'
            if ($res -match 'RESULT: OK (.+)$')     { $kind = 'ok';   $info = "系統記錄 $($matches[1].Trim())" }
            elseif ($res -match 'RESULT: DRYRUN')   { $kind = 'test'; $info = '測試模式，沒有送出打卡' }
            elseif ($res -match 'RESULT: FAIL (.+)$') {
                $kind = 'fail'
                $why  = $matches[1].Trim()
                $info = switch -Regex ($why) {
                    'login-expired' { '打卡網頁登入過期，要重新登入'; break }
                    'no-wifi'       { '連不上 guest_tung'; break }
                    'no-chrome'     { '找不到 Chrome'; break }
                    'no-result'     { '沒拿到網頁回應'; break }
                    default {
                        $step = @($lines | Where-Object { $_ -match '✗ 步驟' }) | Select-Object -Last 1
                        if ($step) { $step.Trim() } else { $why }
                    }
                }
            }
            $png = $pngs | Where-Object { $_.Time -ge $start -and $_.Time -le $start.AddMinutes(12) } |
                   Sort-Object Time | Select-Object -Last 1
            [pscustomobject]@{ Start = $start; Kind = $kind; Info = $info; Shot = $png.Path; Detail = ($lines -join "`r`n") }
        }
    }
    @($runs | Sort-Object Start -Descending)
}

function Get-VersionLine {
    $v = @(Get-Content $script:VersionFile -Encoding UTF8 -ErrorAction SilentlyContinue)
    if (-not $v) { return @{ Sha = ''; Label = '未知（還沒透過自動更新裝過）' } }
    $sha = "$($v[0])".Trim()
    $label = if ($v.Count -ge 2 -and $v[1]) { "$($v[1])（$($sha.Substring(0, [Math]::Min(7, $sha.Length))))" } else { $sha.Substring(0, [Math]::Min(7, $sha.Length)) }
    @{ Sha = $sha; Label = $label }
}

function Get-SleepSetting([string]$Name, [string]$Default) {
    $v = Read-Param $script:SettingsFile $Name
    if ($v -match '^([01]\d|2[0-3]):[0-5]\d$') { $v } else { $Default }
}

# 這台電腦是不是「新式待命」（Modern Standby）：新式的睡著時排程通常照跑，打卡多半不用叫醒（用電池時有些會斷網，不保證）；
# 舊式的是真的睡死，要靠喚醒計時器叫醒，常常叫不醒或醒了又睡回去，打不了卡。
# 讀 GetPwrCapabilities 回傳結構第 20 個位元組（AoAc 欄位）；powercfg /a 的文字會照系統語言翻譯，不好判斷
Add-Type -Namespace Win32 -Name PowrProf -MemberDefinition '[DllImport("powrprof.dll")] public static extern bool GetPwrCapabilities(byte[] caps);'
$caps = New-Object byte[] 128   # 結構實際 72 bytes，留大一點
$script:ModernStandby = [Win32.PowrProf]::GetPwrCapabilities($caps) -and $caps[20] -ne 0
$script:HasLid = $caps[2] -ne 0   # LidPresent：桌機沒有蓋子，就不顯示蓋子那列

# Windows 電源設定：刻意不在這裡改，只顯示插電時目前的值和建議，按鈕直接打開 Windows 的設定頁讓本人自己調。
# 建議依睡眠種類不同（見上面 $script:ModernStandby）：
#   兩種都要：睡眠、休眠從不；闔上蓋子不做任何事
#   新式待命：螢幕一關就進待命，所以要「待命時網路」保持連線；沒有的話螢幕也要設從不
#   舊式睡眠：關螢幕只是螢幕暗掉，電腦還醒著，設多少都不影響打卡
function Format-Minutes([int]$M) {
    if ($M -eq 0) { '從不' } elseif ($M -ge 60 -and $M % 60 -eq 0) { "$($M / 60) 小時" } else { "$M 分鐘" }
}
# 讀插電時的值：powercfg 的輸出會照系統語言翻譯，但最後兩個 0x 數值固定是「插電、用電池」。
# 用 /qh 才讀得到隱藏的設定（待命時網路、蓋子）；讀不到回 -1
function Get-PowerAc([string]$Sub, [string]$Key) {
    $hex = @(powercfg /qh SCHEME_CURRENT $Sub $Key | Select-String '0x[0-9a-fA-F]{8}' | ForEach-Object { $_.Matches[0].Value })
    if ($hex.Count -lt 2) { return -1 }
    [int][Convert]::ToInt64($hex[-2], 16)
}
# 每列回傳 @(狀態, 文字)：狀態 ok / warn / na
function Get-PowerAdvice {
    $scr = Get-PowerAc SUB_VIDEO VIDEOIDLE; $slp = Get-PowerAc SUB_SLEEP STANDBYIDLE
    $hib = Get-PowerAc SUB_SLEEP HIBERNATEIDLE; $lid = Get-PowerAc SUB_BUTTONS LIDACTION
    $net = if ($script:ModernStandby) { Get-PowerAc SUB_NONE CONNECTIVITYINSTANDBY } else { -1 }
    $rows = @()
    $rows += , $(if ($slp -lt 0) { 'na', '睡眠：讀不到' } elseif ($slp -eq 0) { 'ok', '睡眠：從不' } else { 'warn', "睡眠：$(Format-Minutes ([Math]::Round($slp / 60)))（建議改成從不）" })
    $rows += , $(if ($hib -lt 0) { 'na', '休眠：讀不到' } elseif ($hib -eq 0) { 'ok', '休眠：從不' } else { 'warn', "休眠：$(Format-Minutes ([Math]::Round($hib / 60)))（建議改成從不）" })
    if ($script:ModernStandby) {
        $rows += , $(switch ($net) { 1 { 'ok', '待命時網路：保持連線（螢幕關掉、待命中也能打卡）' }
                                     0 { 'warn', '待命時網路：中斷（螢幕一關就斷網；這項不好改，把關閉螢幕設成從不就好）' }
                                     2 { 'warn', '待命時網路：由 Windows 決定（可能斷網；把關閉螢幕設成從不最保險）' }
                                     default { 'na', '待命時網路：讀不到' } })
        $scrTxt = if ($scr -le 0) { '從不' } else { Format-Minutes ([Math]::Round($scr / 60)) }
        $rows += , $(if ($scr -lt 0) { 'na', '關閉螢幕：讀不到' }
                     elseif ($scr -eq 0 -or $net -eq 1) { 'ok', "關閉螢幕：$scrTxt$(if ($scr -gt 0) { '（待命時網路有連著，可以）' })" }
                     else { 'warn', "關閉螢幕：$scrTxt（這台螢幕一關就待命、可能斷網，建議改成從不）" })
    } else {
        $rows += , $(if ($scr -lt 0) { 'na', '關閉螢幕：讀不到' }
                     else { 'ok', "關閉螢幕：$(if ($scr -eq 0) { '從不' } else { Format-Minutes ([Math]::Round($scr / 60)) })（舊式睡眠只是螢幕暗掉，不影響打卡）" })
    }
    if ($script:HasLid) {
        $rows += , $(if ($lid -lt 0) { 'na', '闔上蓋子：讀不到' } elseif ($lid -eq 0) { 'ok', '闔上蓋子：不做任何事' }
                     else { 'warn', "闔上蓋子：$(@('', '睡眠', '休眠', '關機')[[Math]::Min($lid, 3)])（建議改成「不做任何事」，在控制台的「電源選項」改）" })
    }
    $rows
}
