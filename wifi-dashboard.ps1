#Requires -Version 5.1
# Tung WiFi 控制面板：首頁（狀態、打卡、最近記錄）和設定頁
# 檔名不要改：大家桌面上的捷徑都指向這支
# XAML 直接寫在這支裡：自動更新只檢查 .ps1 的語法，畫面跟程式放一起才不會只更新到一半

# 要在載入 WPF 之前宣告支援高解析度，不然 Windows 會把畫面放大，字會糊
Add-Type -Namespace Win32 -Name Native -MemberDefinition @"
[DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr c);
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
"@
[AppContext]::SetSwitch('Switch.System.Windows.DoNotScaleForDpiChanges', $false)
try { if (-not [Win32.Native]::SetProcessDpiAwarenessContext([IntPtr](-4))) { [void][Win32.Native]::SetProcessDPIAware() } }
catch { [void][Win32.Native]::SetProcessDPIAware() }   # Windows 10 1703 以前沒有這個函式

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$script:Dir = $PSScriptRoot
. (Join-Path $script:Dir "dashboard-lib.ps1")

# ══════════════════════════════════════════════════════════════
# 畫面
# ══════════════════════════════════════════════════════════════

$Xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Tung WiFi" Width="720" Height="640" MinWidth="520" MinHeight="460" WindowStartupLocation="CenterScreen"
        UseLayoutRounding="True" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft JhengHei UI" FontSize="13.5"
        Background="{DynamicResource Bg}" Foreground="{DynamicResource Text}">
  <Window.Resources>
    <FontFamily x:Key="IconFont">Segoe Fluent Icons, Segoe MDL2 Assets</FontFamily>
    <Style x:Key="Focus"><Setter Property="Control.Template"><Setter.Value><ControlTemplate>
      <Border Margin="-3" CornerRadius="19" BorderThickness="1.5" BorderBrush="{DynamicResource Accent}"/>
    </ControlTemplate></Setter.Value></Setter></Style>

    <!-- 按鈕共用同一個樣板：外觀由 Background／BorderBrush 決定，滑過和按下疊一層淡色 -->
    <Style x:Key="Pill" TargetType="Button">
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Line}"/>
      <Setter Property="Padding" Value="16,0"/>
      <Setter Property="Height" Value="32"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Grid>
          <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="16"/>
          <Border x:Name="over" Background="{DynamicResource Text}" CornerRadius="16" Opacity="0"/>
          <ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="over" Property="Opacity" Value="0.07"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="over" Property="Opacity" Value="0.14"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.5"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Primary" TargetType="Button" BasedOn="{StaticResource Pill}">
      <Setter Property="Background" Value="{DynamicResource Accent}"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="Foreground" Value="{DynamicResource OnAccent}"/>
    </Style>
    <Style x:Key="Row" TargetType="Button">
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="bd" CornerRadius="8" Padding="12,8" Background="Transparent">
          <ContentPresenter HorizontalAlignment="Stretch" VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
          <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="bd" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="bd" Property="Opacity" Value="0.7"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter TargetName="bd" Property="Opacity" Value="0.4"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Switch" TargetType="CheckBox">
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="CheckBox">
        <Grid Width="40" Height="22" Background="Transparent">
          <Border x:Name="track" CornerRadius="11" Background="{DynamicResource Line}" BorderBrush="{DynamicResource Text3}" BorderThickness="1"/>
          <Ellipse x:Name="knob" Width="14" Height="14" Fill="{DynamicResource Text2}" HorizontalAlignment="Left" Margin="4,0"/>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsChecked" Value="True">
            <Setter TargetName="track" Property="Background" Value="{DynamicResource Accent}"/>
            <Setter TargetName="track" Property="BorderBrush" Value="{DynamicResource Accent}"/>
            <Setter TargetName="knob" Property="Fill" Value="{DynamicResource OnAccent}"/>
            <Setter TargetName="knob" Property="HorizontalAlignment" Value="Right"/>
          </Trigger>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="knob" Property="Width" Value="16"/><Setter TargetName="knob" Property="Height" Value="16"/><Setter TargetName="knob" Property="Margin" Value="3,0"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ComboBoxItem">
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ComboBoxItem">
        <Border x:Name="bd" CornerRadius="7" Padding="10,5" Background="Transparent"><ContentPresenter/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="bd" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter Property="Foreground" Value="{DynamicResource Accent}"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ComboBox">
      <Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Foreground" Value="{DynamicResource Text}"/>
      <Setter Property="Height" Value="30"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="MaxDropDownHeight" Value="230"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ComboBox">
        <Grid>
          <ToggleButton Focusable="False" ClickMode="Press" IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
            <ToggleButton.Template><ControlTemplate TargetType="ToggleButton">
              <Border x:Name="bd" CornerRadius="15" BorderThickness="1" BorderBrush="{DynamicResource Line}" Background="Transparent">
                <TextBlock Text="&#xE70D;" FontFamily="{StaticResource IconFont}" FontSize="9" Foreground="{DynamicResource Text2}" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,12,0"/>
              </Border>
              <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="{DynamicResource Hover}"/></Trigger></ControlTemplate.Triggers>
            </ControlTemplate></ToggleButton.Template>
          </ToggleButton>
          <ContentPresenter Content="{TemplateBinding SelectionBoxItem}" IsHitTestVisible="False" VerticalAlignment="Center" Margin="13,0,28,0"/>
          <Popup x:Name="PART_Popup" IsOpen="{TemplateBinding IsDropDownOpen}" AllowsTransparency="True" Placement="Bottom" PopupAnimation="{DynamicResource {x:Static SystemParameters.ComboBoxPopupAnimationKey}}">
            <Border Margin="8,4,8,12" MinWidth="{TemplateBinding ActualWidth}" MaxHeight="{TemplateBinding MaxDropDownHeight}" CornerRadius="12" Padding="4" Background="{DynamicResource Glass}" BorderBrush="{DynamicResource Line}" BorderThickness="1">
              <Border.Effect><DropShadowEffect BlurRadius="12" ShadowDepth="2" Opacity="0.18" Direction="270"/></Border.Effect>
              <ScrollViewer VerticalScrollBarVisibility="Auto"><ItemsPresenter/></ScrollViewer>
            </Border>
          </Popup>
        </Grid>
        <ControlTemplate.Triggers><Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger></ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Field" TargetType="TextBox">
      <Setter Property="Foreground" Value="{DynamicResource Text}"/><Setter Property="CaretBrush" Value="{DynamicResource Text}"/>
      <Setter Property="Width" Value="84"/><Setter Property="Height" Value="30"/><Setter Property="TextAlignment" Value="Right"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="TextBox">
        <Border x:Name="bd" CornerRadius="15" BorderThickness="1" BorderBrush="{DynamicResource Line}"><ScrollViewer x:Name="PART_ContentHost" Margin="10,0" VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers><Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="bd" Property="BorderBrush" Value="{DynamicResource Accent}"/></Trigger></ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Group" TargetType="Border">
      <Setter Property="CornerRadius" Value="14"/><Setter Property="Background" Value="{DynamicResource Sheet}"/><Setter Property="BorderBrush" Value="{DynamicResource Line}"/>
      <Setter Property="BorderThickness" Value="1"/><Setter Property="Padding" Value="18,4"/>
    </Style>
    <Style x:Key="Item" TargetType="DockPanel"><Setter Property="Margin" Value="0,11"/></Style>
    <Style x:Key="Head" TargetType="TextBlock"><Setter Property="Foreground" Value="{DynamicResource Text2}"/><Setter Property="FontSize" Value="12.5"/><Setter Property="Margin" Value="18,18,0,7"/></Style>
    <Style x:Key="Cut" TargetType="Border"><Setter Property="Height" Value="1"/><Setter Property="Background" Value="{DynamicResource Line}"/></Style>
    <Style x:Key="Log" TargetType="TextBox">
      <Setter Property="IsReadOnly" Value="True"/><Setter Property="BorderThickness" Value="0"/><Setter Property="Background" Value="Transparent"/><Setter Property="Foreground" Value="{DynamicResource Text2}"/>
      <Setter Property="FontSize" Value="12.5"/><Setter Property="MaxHeight" Value="220"/><Setter Property="Margin" Value="0,2,0,12"/><Setter Property="VerticalScrollBarVisibility" Value="Auto"/><Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="Dim" TargetType="TextBlock"><Setter Property="Foreground" Value="{DynamicResource Text2}"/><Setter Property="FontSize" Value="12.5"/></Style>
    <Style x:Key="Rule" TargetType="Border"><Setter Property="Height" Value="1"/><Setter Property="Background" Value="{DynamicResource Line}"/><Setter Property="Margin" Value="12,4"/></Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="8"/><Setter Property="MinWidth" Value="8"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar">
        <Track x:Name="PART_Track" IsDirectionReversed="True"><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb">
          <Border Margin="2,0" CornerRadius="2" Background="{DynamicResource Text2}" Opacity="0.4"/>
        </ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
  </Window.Resources>

  <Grid>
    <Rectangle Fill="{DynamicResource Glow}" Height="260" VerticalAlignment="Top" IsHitTestVisible="False"/>
    <Grid x:Name="Main" Margin="20,14,20,18">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>

      <!-- 上方膠囊：名稱在左、其他功能在右 -->
      <Border CornerRadius="21" Height="42" Background="{DynamicResource Glass}" BorderBrush="{DynamicResource Line}" BorderThickness="1" Padding="14,0,5,0">
        <DockPanel LastChildFill="False">
          <Button x:Name="BackBtn" Style="{StaticResource Pill}" BorderBrush="Transparent" Padding="8,0,12,0" Margin="-8,0,0,0" VerticalAlignment="Center" Visibility="Collapsed">
            <StackPanel Orientation="Horizontal"><TextBlock Text="&#xE76B;" FontFamily="{StaticResource IconFont}" FontSize="11" Margin="0,0,7,0" VerticalAlignment="Center"/><TextBlock Text="首頁"/></StackPanel>
          </Button>
          <StackPanel x:Name="Brand" Orientation="Horizontal">
          <Canvas Width="20" Height="20" VerticalAlignment="Center" Margin="0,0,10,0">
            <Path Stroke="{DynamicResource Accent}" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Data="M2.2,7.2 A11.4,11.4 0 0 1 17.8,7.2 M5,10.4 A7.2,7.2 0 0 1 8,8.6"/>
            <Ellipse Canvas.Left="7.4" Canvas.Top="8.6" Width="10.4" Height="10.4" Stroke="{DynamicResource Accent}" StrokeThickness="1.6"/>
            <Path Stroke="{DynamicResource Accent}" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Data="M12.6,11.4 L12.6,14 L14.4,14.9"/>
          </Canvas>
          <TextBlock VerticalAlignment="Center" FontSize="14.5"><Run Text="Tung"/><Run Text=" WiFi" Foreground="{DynamicResource Accent}"/></TextBlock>
          </StackPanel>
          <Button x:Name="SetBtn" DockPanel.Dock="Right" Style="{StaticResource Pill}" Width="32" Padding="0" Margin="6,0,0,0" VerticalAlignment="Center" ToolTip="設定" AutomationProperties.Name="設定">
            <TextBlock Text="&#xE713;" FontFamily="{StaticResource IconFont}" FontSize="14"/>
          </Button>
          <Button x:Name="MoreBtn" DockPanel.Dock="Right" Style="{StaticResource Pill}" Padding="12,0" VerticalAlignment="Center">
            <StackPanel Orientation="Horizontal"><TextBlock Text="更多"/><TextBlock Text="&#xE70D;" FontFamily="{StaticResource IconFont}" FontSize="9" Margin="7,0,0,0" VerticalAlignment="Center"/></StackPanel>
          </Button>
        </DockPanel>
      </Border>
      <Popup x:Name="More" PlacementTarget="{Binding ElementName=MoreBtn}" Placement="Bottom" HorizontalOffset="-140" VerticalOffset="4" StaysOpen="False" AllowsTransparency="True"
             PopupAnimation="{DynamicResource {x:Static SystemParameters.MenuPopupAnimationKey}}">
        <Border Margin="12,4,12,16" Width="212" CornerRadius="14" Padding="5" Background="{DynamicResource Glass}" BorderBrush="{DynamicResource Line}" BorderThickness="1"
                TextElement.Foreground="{DynamicResource Text}" KeyboardNavigation.DirectionalNavigation="Cycle" KeyboardNavigation.TabNavigation="Cycle">
          <Border.Effect><DropShadowEffect BlurRadius="14" ShadowDepth="2" Opacity="0.18" Direction="270"/></Border.Effect>
          <StackPanel x:Name="MoreItems">
            <Button x:Name="MiLogin" Style="{StaticResource Row}" Content="登入 WiFi"/>
            <Button x:Name="MiNet" Style="{StaticResource Row}" Content="檢查網路"/>
            <Button x:Name="MiMonitor" Style="{StaticResource Row}" Content="停止監控"/>
            <Border Style="{StaticResource Rule}"/>
            <Button x:Name="MiQr" Style="{StaticResource Row}" Content="行動祕書 QR 登入"/>
            <Button x:Name="MiPw" Style="{StaticResource Row}" Content="行動祕書帳密登入"/>
          </StackPanel>
        </Border>
      </Popup>

      <Grid x:Name="Home" Grid.Row="1">
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
      <!-- 現在的狀態：一句話，有問題時旁邊直接給解法 -->
      <DockPanel Margin="14,24,6,0">
        <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
          <Button x:Name="FixBtn" Style="{StaticResource Pill}" Height="36" Margin="0,0,8,0" Visibility="Collapsed"/>
          <Button x:Name="PunchBtn" Style="{StaticResource Primary}" Height="36" Padding="22,0" Content="立即打卡"/>
        </StackPanel>
        <Ellipse x:Name="Dot" Width="9" Height="9" VerticalAlignment="Top" Margin="0,10,12,0" Fill="{DynamicResource Text3}"/>
        <StackPanel>
          <TextBlock x:Name="Headline" FontSize="21" Text="正在讀取狀態…" TextTrimming="CharacterEllipsis" AutomationProperties.LiveSetting="Polite"/>
          <TextBlock x:Name="Subline" Style="{StaticResource Dim}" Margin="0,4,0,0" TextWrapping="Wrap"/>
        </StackPanel>
      </DockPanel>

      <!-- 今天的時間軸 -->
      <StackPanel Grid.Row="1" Margin="14,24,14,0">
        <Canvas x:Name="Day" Height="46"/>
        <DockPanel Margin="0,6,0,0">
          <TextBlock x:Name="NextText" DockPanel.Dock="Right" Style="{StaticResource Dim}"/>
          <TextBlock x:Name="LastText" Style="{StaticResource Dim}" TextTrimming="CharacterEllipsis" Margin="0,0,16,0"/>
        </DockPanel>
      </StackPanel>

      <!-- 最近的打卡 -->
      <Border Grid.Row="2" Margin="0,18,0,0" CornerRadius="14" Background="{DynamicResource Sheet}" BorderBrush="{DynamicResource Line}" BorderThickness="1" Padding="6">
        <Grid>
          <TextBlock x:Name="Empty" Style="{StaticResource Dim}" Text="還沒有打卡記錄" HorizontalAlignment="Center" VerticalAlignment="Center" Visibility="Collapsed"/>
          <ScrollViewer VerticalScrollBarVisibility="Auto" Focusable="False">
            <ItemsControl x:Name="Runs" Focusable="False"><ItemsControl.ItemTemplate><DataTemplate>
              <Button Style="{StaticResource Row}" Tag="{Binding}" AutomationProperties.Name="{Binding Label}">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="112"/><ColumnDefinition Width="62"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <TextBlock Text="{Binding When}"/>
                  <TextBlock x:Name="kind" Grid.Column="1" Text="{Binding KindText}" Foreground="{DynamicResource Text2}"/>
                  <TextBlock Grid.Column="2" Text="{Binding Info}" Foreground="{DynamicResource Text2}" TextTrimming="CharacterEllipsis"/>
                  <TextBlock x:Name="shot" Grid.Column="3" Text="&#xE91B;" FontFamily="{StaticResource IconFont}" Foreground="{DynamicResource Text3}" VerticalAlignment="Center" Margin="12,0,0,0" ToolTip="有截圖"/>
                </Grid>
              </Button>
              <DataTemplate.Triggers>
                <DataTrigger Binding="{Binding Kind}" Value="ok"><Setter TargetName="kind" Property="Foreground" Value="{DynamicResource Good}"/></DataTrigger>
                <DataTrigger Binding="{Binding Kind}" Value="fail"><Setter TargetName="kind" Property="Foreground" Value="{DynamicResource Crit}"/></DataTrigger>
                <DataTrigger Binding="{Binding Kind}" Value="unknown"><Setter TargetName="kind" Property="Foreground" Value="{DynamicResource Warn}"/></DataTrigger>
                <DataTrigger Binding="{Binding HasShot}" Value="False"><Setter TargetName="shot" Property="Visibility" Value="Hidden"/></DataTrigger>
              </DataTemplate.Triggers>
            </DataTemplate></ItemsControl.ItemTemplate></ItemsControl>
          </ScrollViewer>
        </Grid>
      </Border>
      </Grid>

      <!-- 設定：一頁到底 -->
      <ScrollViewer x:Name="Settings" Grid.Row="1" Visibility="Collapsed" Margin="0,6,-12,0" Padding="0,0,12,0" VerticalScrollBarVisibility="Auto" Focusable="False">
        <StackPanel>
          <TextBlock Style="{StaticResource Head}" Text="自動化"/>
          <Border Style="{StaticResource Group}"><StackPanel>
            <DockPanel Style="{StaticResource Item}">
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="16,0,0,0"><Button x:Name="TeleSetup" Style="{StaticResource Pill}" Height="30" Padding="14,0" Content="設定" /><CheckBox x:Name="TeleSw" Style="{StaticResource Switch}" Margin="12,0,0,0" AutomationProperties.Name="Telegram 指令"/></StackPanel>
              <StackPanel VerticalAlignment="Center"><TextBlock Text="Telegram 指令"/><TextBlock x:Name="TeleSub" Style="{StaticResource Dim}" TextWrapping="Wrap" Margin="0,2,0,0"/></StackPanel>
            </DockPanel>
            <Border Style="{StaticResource Cut}"/>
            <DockPanel Style="{StaticResource Item}">
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="16,0,0,0"><Button x:Name="ShiftHelp" Style="{StaticResource Pill}" Height="30" Padding="14,0" Content="怎麼填" /><Button x:Name="ShiftEdit" Style="{StaticResource Pill}" Height="30" Padding="14,0" Content="編輯班表" Margin="6,0,0,0"/><CheckBox x:Name="BookSw" Style="{StaticResource Switch}" Margin="12,0,0,0" AutomationProperties.Name="依班表自動打卡"/></StackPanel>
              <StackPanel VerticalAlignment="Center"><TextBlock Text="依班表自動打卡"/><TextBlock x:Name="BookSub" Style="{StaticResource Dim}" TextWrapping="Wrap" Margin="0,2,0,0"/></StackPanel>
            </DockPanel>
            <Border Style="{StaticResource Cut}"/>
            <DockPanel Style="{StaticResource Item}">
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="16,0,0,0"><CheckBox x:Name="AutoSw" Style="{StaticResource Switch}" Margin="12,0,0,0" AutomationProperties.Name="自動更新"/></StackPanel>
              <StackPanel VerticalAlignment="Center"><TextBlock Text="自動更新"/><TextBlock x:Name="AutoSub" Style="{StaticResource Dim}" TextWrapping="Wrap" Margin="0,2,0,0"/></StackPanel>
            </DockPanel>
          </StackPanel></Border>
          <TextBlock Style="{StaticResource Head}" Text="電源"/>
          <Border Style="{StaticResource Group}"><StackPanel>
            <DockPanel Style="{StaticResource Item}">
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="16,0,0,0"><ComboBox x:Name="SleepAt" Width="84" AutomationProperties.Name="幾點睡"/><TextBlock Text="到" Style="{StaticResource Dim}" VerticalAlignment="Center" Margin="8,0"/><ComboBox x:Name="WakeAt" Width="84" AutomationProperties.Name="幾點醒"/><CheckBox x:Name="SleepSw" Style="{StaticResource Switch}" Margin="12,0,0,0" AutomationProperties.Name="夜間睡眠"/></StackPanel>
              <StackPanel VerticalAlignment="Center"><TextBlock Text="夜間睡眠"/><TextBlock x:Name="SleepSub" Style="{StaticResource Dim}" TextWrapping="Wrap" Margin="0,2,0,0"/></StackPanel>
            </DockPanel>
            <Border Style="{StaticResource Cut}"/>
            <DockPanel Style="{StaticResource Item}">
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="16,0,0,0"><Button x:Name="PowerOpen" Style="{StaticResource Pill}" Height="30" Padding="14,0" Content="開啟" /></StackPanel>
              <StackPanel VerticalAlignment="Center"><TextBlock Text="Windows 電源設定"/><TextBlock x:Name="PowerSub" Style="{StaticResource Dim}" TextWrapping="Wrap" Margin="0,2,0,0"/></StackPanel>
            </DockPanel>
          </StackPanel></Border>
          <TextBlock Style="{StaticResource Head}" Text="版本"/>
          <Border Style="{StaticResource Group}"><StackPanel>
            <DockPanel Style="{StaticResource Item}">
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="16,0,0,0"><Button x:Name="Rollback" Style="{StaticResource Pill}" Height="30" Padding="14,0" Content="還原上一版" /><Button x:Name="Check" Style="{StaticResource Pill}" Height="30" Padding="14,0" Content="檢查更新" Margin="6,0,0,0"/></StackPanel>
              <StackPanel VerticalAlignment="Center"><TextBlock Text="目前版本"/><TextBlock x:Name="VerSub" Style="{StaticResource Dim}" TextWrapping="Wrap" Margin="0,2,0,0"/></StackPanel>
            </DockPanel>
          </StackPanel></Border>
          <Border x:Name="NewBox" Style="{StaticResource Group}" Margin="0,8,0,0" Visibility="Collapsed"><DockPanel Style="{StaticResource Item}">
            <Button x:Name="Apply" DockPanel.Dock="Right" Style="{StaticResource Primary}" Height="30" Margin="16,0,0,0" VerticalAlignment="Top" Content="立即更新"/>
            <StackPanel><TextBlock x:Name="NewHead"/><TextBlock x:Name="NewText" Style="{StaticResource Dim}" TextWrapping="Wrap" Margin="0,4,0,0" LineHeight="20"/></StackPanel>
          </DockPanel></Border>
          <Button x:Name="AdvBtn" Style="{StaticResource Row}" HorizontalAlignment="Left" Margin="6,12,0,4">
            <StackPanel Orientation="Horizontal"><TextBlock Text="進階" Foreground="{DynamicResource Text2}" FontSize="12.5"/><TextBlock x:Name="AdvArrow" Text="&#xE70D;" FontFamily="{StaticResource IconFont}" FontSize="9" Foreground="{DynamicResource Text2}" VerticalAlignment="Center" Margin="7,0,0,0"/></StackPanel>
          </Button>
          <StackPanel x:Name="Adv" Visibility="Collapsed">
          <Border Style="{StaticResource Group}"><StackPanel>
            <DockPanel Style="{StaticResource Item}">
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="16,0,0,0"><ComboBox x:Name="PSsid" Width="150" AutomationProperties.Name="WiFi 名稱"/></StackPanel>
              <StackPanel VerticalAlignment="Center"><TextBlock Text="WiFi 名稱"/></StackPanel>
            </DockPanel>
            <Border Style="{StaticResource Cut}"/>
            <DockPanel Style="{StaticResource Item}">
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="16,0,0,0"><TextBox x:Name="PPoll" Style="{StaticResource Field}" AutomationProperties.Name="保底檢查間隔"/></StackPanel>
              <StackPanel VerticalAlignment="Center"><TextBlock Text="保底檢查間隔（秒）"/><TextBlock Style="{StaticResource Dim}" TextWrapping="Wrap" Margin="0,2,0,0" Text="預設 180"/></StackPanel>
            </DockPanel>
            <Border Style="{StaticResource Cut}"/>
            <DockPanel Style="{StaticResource Item}">
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="16,0,0,0"><TextBox x:Name="PEvent" Style="{StaticResource Field}" AutomationProperties.Name="事件掃描間隔"/></StackPanel>
              <StackPanel VerticalAlignment="Center"><TextBlock Text="事件掃描間隔（秒）"/><TextBlock Style="{StaticResource Dim}" TextWrapping="Wrap" Margin="0,2,0,0" Text="預設 3"/></StackPanel>
            </DockPanel>
            <Border Style="{StaticResource Cut}"/>
            <DockPanel Style="{StaticResource Item}">
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="16,0,0,0"><TextBox x:Name="PDebounce" Style="{StaticResource Field}" AutomationProperties.Name="重複觸發冷卻"/></StackPanel>
              <StackPanel VerticalAlignment="Center"><TextBlock Text="重複觸發冷卻（秒）"/><TextBlock Style="{StaticResource Dim}" TextWrapping="Wrap" Margin="0,2,0,0" Text="預設 15"/></StackPanel>
            </DockPanel>
            <Border Style="{StaticResource Cut}"/>
            <DockPanel Style="{StaticResource Item}">
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="16,0,0,0"><TextBox x:Name="PMaxLog" Style="{StaticResource Field}" AutomationProperties.Name="日誌大小上限"/></StackPanel>
              <StackPanel VerticalAlignment="Center"><TextBlock Text="日誌大小上限（KB）"/><TextBlock Style="{StaticResource Dim}" TextWrapping="Wrap" Margin="0,2,0,0" Text="預設 500"/></StackPanel>
            </DockPanel>
            <Border Style="{StaticResource Cut}"/>
            <DockPanel Style="{StaticResource Item}"><Button x:Name="SaveBtn" DockPanel.Dock="Right" Style="{StaticResource Primary}" Height="30" Content="儲存"/><TextBlock x:Name="SaveMsg" Style="{StaticResource Dim}" VerticalAlignment="Center"/></DockPanel>
          </StackPanel></Border>
          <TextBlock Style="{StaticResource Head}" Text="監控日誌"/>
          <Border Style="{StaticResource Group}"><TextBox x:Name="MonLog" Style="{StaticResource Log}" AutomationProperties.Name="監控日誌"/></Border>
          <TextBlock Style="{StaticResource Head}" Text="更新紀錄"/>
          <Border Style="{StaticResource Group}"><TextBox x:Name="UpdLog" Style="{StaticResource Log}" MaxHeight="140" AutomationProperties.Name="更新紀錄"/></Border>
          </StackPanel>
          <Border Height="8"/>
        </StackPanel>
      </ScrollViewer>
    </Grid>

    <!-- 確認與說明視窗：後面往底色淡掉，不變黑 -->
    <Grid x:Name="Over" Visibility="Collapsed" KeyboardNavigation.TabNavigation="Cycle" KeyboardNavigation.ControlTabNavigation="Cycle">
      <Rectangle x:Name="Veil" Fill="{DynamicResource Bg}" Opacity="0.55"/>
      <Border CornerRadius="18" Background="{DynamicResource Glass}" BorderBrush="{DynamicResource Line}" BorderThickness="1" Padding="24,20,20,18" MaxWidth="500" MinWidth="320" Margin="24" HorizontalAlignment="Center" VerticalAlignment="Center">
        <Border.Effect><DropShadowEffect BlurRadius="24" ShadowDepth="3" Opacity="0.2" Direction="270"/></Border.Effect>
        <DockPanel>
          <TextBlock x:Name="DlgTitle" DockPanel.Dock="Top" FontSize="17"/>
          <StackPanel DockPanel.Dock="Bottom" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,18,0,0">
            <Button x:Name="DlgCancel" Style="{StaticResource Pill}" IsCancel="True"/>
            <Button x:Name="DlgOk" Style="{StaticResource Primary}" Margin="8,0,0,0"/>
          </StackPanel>
          <ScrollViewer MaxHeight="300" Margin="0,10,0,0" VerticalScrollBarVisibility="Auto" Focusable="False">
            <TextBox x:Name="DlgText" IsReadOnly="True" BorderThickness="0" Background="Transparent" Foreground="{DynamicResource Text2}" TextWrapping="Wrap" Padding="0" Margin="-2,0,8,0" IsTabStop="False"/>
          </ScrollViewer>
        </DockPanel>
      </Border>
    </Grid>
  </Grid>
</Window>
'@

$win = [Windows.Markup.XamlReader]::Parse($Xaml)
$ui = @{}
foreach ($m in [regex]::Matches($Xaml, 'x:Name="([A-Z]\w+)"')) { $n = $m.Groups[1].Value; $ui[$n] = $win.FindName($n) }
$ico = Join-Path $script:Dir 'app.ico'
if (Test-Path $ico) { $win.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([IO.MemoryStream]::new([IO.File]::ReadAllBytes($ico))) }

$Palette = @{
    Dark  = @{ Bg = '#1D2025'; Sheet = '#C8262A30'; Glass = '#F02A2F36'; Line = '#16FFFFFF'; Hover = '#0DFFFFFF'; Text = '#DDE1E7'; Text2 = '#A0A8B4'; Text3 = '#79828F'
               Accent = '#86B7D5'; OnAccent = '#14222C'; Good = '#83C2A0'; Warn = '#DDB473'; Crit = '#E5938A'; Glow = '#1486B7D5' }
    Light = @{ Bg = '#EDF0F3'; Sheet = '#D9FFFFFF'; Glass = '#F2FAFBFC'; Line = '#14000000'; Hover = '#0A000000'; Text = '#262B32'; Text2 = '#58616E'; Text3 = '#747D8A'
               Accent = '#2F7096'; OnAccent = '#FFFFFF'; Good = '#2C7651'; Warn = '#8A5F12'; Crit = '#B1443A'; Glow = '#182F7096' }
}
function Test-Dark { (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction SilentlyContinue).AppsUseLightTheme -ne 1 }
function Set-TitleBar { $h = (New-Object Windows.Interop.WindowInteropHelper $win).Handle; $v = [int]$script:Dark; [void][Win32.Native]::DwmSetWindowAttribute($h, 20, [ref]$v, 4) }
function Set-Theme([bool]$Dark) {
    $script:Dark = $Dark
    $p = if ($Dark) { $Palette.Dark } else { $Palette.Light }
    foreach ($k in $p.Keys) {
        $c = [Windows.Media.ColorConverter]::ConvertFromString($p[$k])
        $b = if ($k -eq 'Glow') {   # 顏色只留在左上角名稱附近
            $g = New-Object Windows.Media.RadialGradientBrush $c, ([Windows.Media.Color]::FromArgb(0, $c.R, $c.G, $c.B))
            $g.Center = $g.GradientOrigin = '0.1,0'; $g.RadiusX = 0.6; $g.RadiusY = 1; $g
        } else { New-Object Windows.Media.SolidColorBrush $c }
        $win.Resources[$k] = $b.PSObject.BaseObject   # PowerShell 會多包一層 PSObject，WPF 不認得
    }
    Set-TitleBar
}

# ══════════════════════════════════════════════════════════════
# 背景工作：查狀態、開關監控都在另一條執行緒，畫面才不會卡
# ══════════════════════════════════════════════════════════════

$S = [hashtable]::Synchronized(@{
    Stop = $false; Seq = 0; State = $null; Set = $null; Upd = $null; Refresh = $false; Restart = $false
    Sent = 0; Done = 0   # 畫面只加 Sent、背景只加 Done，相等代表都做完了
    Cmd  = New-Object 'Collections.Concurrent.ConcurrentQueue[string]'
    Msg  = New-Object 'Collections.Concurrent.ConcurrentQueue[object]'
    Wake = New-Object Threading.AutoResetEvent $false
})

$Worker = {
    param($S, $Dir)
    $script:Dir = $Dir
    . (Join-Path $Dir 'dashboard-lib.ps1')
    $script:SSID = Read-Setting 'SSID'

    function Test-Online {
        foreach ($c in @(
            @{ Uri = 'http://connectivitycheck.gstatic.com/generate_204'; Code = 204; Body = $null },
            @{ Uri = 'http://www.msftconnecttest.com/connecttest.txt';    Code = 200; Body = 'Microsoft Connect Test' }
        )) {
            try {
                $r = Invoke-WebRequest -Uri $c.Uri -UseBasicParsing -TimeoutSec 5 -ErrorAction Stop
                if ($r.StatusCode -eq $c.Code -and (-not $c.Body -or $r.Content -match $c.Body)) { return $true }
            } catch {}
        }
        $false
    }

    function Stop-Monitor {
        Stop-MonitorNow; Start-Sleep -Milliseconds 600
        if (-not (Test-MonitorRunning)) { return }
        # 開機自啟的監控是用最高權限跑的（要能重啟網卡），一般權限停不掉，改用管理員再停一次
        $ok = Invoke-Elevated ("Stop-ScheduledTask -TaskName '$MonitorTask' -ErrorAction SilentlyContinue; " +
            "Get-CimInstance Win32_Process -Filter `"Name='powershell.exe'`" | Where-Object { `$_.CommandLine -match 'wifi-monitor\.ps1' } | " +
            "ForEach-Object { Stop-Process -Id `$_.ProcessId -Force }")
        Start-Sleep -Milliseconds 600
        if (Test-MonitorRunning) {
            $S.Msg.Enqueue(@('監控沒有停止', $(if ($ok) { '請重新開機，或稍後再試一次。' } else { '停止監控需要系統管理員權限，請在確認視窗按「是」。' })))
        }
    }

    # 用自動打卡同一個 Chrome 設定檔開行動祕書：在這裡登入，之後自動打卡就認得
    function Open-PunchLogin([switch]$Password) {
        # 打卡進行中別開：同一個設定檔的視窗會併進正在被自動操作的 Chrome，打卡結束時也會被一起關掉
        if (Test-ProcRunning 'auto-checkin-v2\.ps1(?!.*-Open)') { $S.Msg.Enqueue(@('正在打卡', '等打卡結束（約 1–2 分鐘）再登入。')); return }
        $p = Start-Process powershell.exe -WindowStyle Hidden -PassThru `
            -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$script:CheckinScript`" -Open$(if ($Password) { ' -Password' })"
        $null = $p.Handle   # 先拿住，不然 PS 5.1 結束後讀不到 ExitCode
        $done = $p.WaitForExit(25000)
        if ($done -and $p.ExitCode -eq 1) { $S.Msg.Enqueue(@('找不到 Chrome', '請先安裝 Google Chrome。')); return }
        $how = if (-not $Password) { '在打開的視窗按「開啟掃描」，掃 A000 的登入 QR Code。' }
               elseif ($done -and $p.ExitCode -eq 0) { '在打開的視窗輸入帳號（t＋員工號）和密碼。' }
               else { '沒有切到帳密畫面。停在「行動登入」的話，連點標題 5 下；已經進到首頁就是登入過了；沒看到新視窗，請先關掉舊的再按一次。' }
        $S.Msg.Enqueue(@('登入行動祕書', "$how`n`n登入完請把那個視窗關掉，登入狀態才會存好。"))
    }

    # 跑一支腳本並等它結束；回傳有沒有在時間內跑完
    function Invoke-Script([string]$File, [string]$Arguments, [int]$MaxSec = 30) {
        $p = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -NonInteractive -File `"$(Join-Path $script:Dir $File)`" $Arguments"
        $p.WaitForExit($MaxSec * 1000)
    }
    function Remove-Task([string]$Name) { try { Unregister-ScheduledTask -TaskName $Name -Confirm:$false -ErrorAction Stop } catch {} }

    function Set-Telegram([bool]$On) {
        if ($On) {
            [void](Invoke-Script 'punch\telegram-commands.ps1' '-Install')
            try { Start-ScheduledTask -TaskName TelegramCommands -ErrorAction Stop } catch {}
            Start-Sleep -Milliseconds 800
        } else {
            Remove-Task 'TelegramCommands'
            Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
                Where-Object { $_.CommandLine -match 'telegram-commands\.ps1' } |
                ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        }
    }

    function Set-Book([bool]$On) {
        if (-not $On) { Remove-Task 'NightlyBook'; return }
        [void](Invoke-Script 'punch\nightly-book.ps1' '-Install')
        if (-not (Get-Content (Join-Path $script:Dir 'data\shifts.csv') -ErrorAction SilentlyContinue | Where-Object { $_ -match '^\d{4}-' })) {
            $S.Msg.Enqueue(@('還沒有班表', '功能已開啟，但沒有班表就不會預約。按「編輯班表」填進去，一行一天，例如 2026-12-01,9076。'))
        }
    }

    # 開＝註冊 NightSleep／MorningWake 排程，關＝刪掉（實際動作在 sleep.ps1）
    function Set-Sleep([bool]$On) {
        [void](Invoke-Script 'sleep.ps1' $(if ($On) { '-Install' } else { '-Uninstall' }))
        if (-not $On -or -not (Get-TaskRow 'NightSleep')) { return }
        # 自己打開的就寫旗標，update.ps1「幫大家關一次夜間睡眠」才不會把它關掉
        try { Set-Content (Join-Path $script:Dir 'data\sleep-reset.done') (Get-Date -Format 'yyyy-MM-dd') } catch {}
        # sleep.ps1 用一般權限可能改不到「允許喚醒計時器」；還是停用的話才跳 UAC 補改（最後兩個 0x 是插電、用電池）
        $hex = @(powercfg /qh SCHEME_CURRENT SUB_SLEEP RTCWAKE | Select-String '0x[0-9a-fA-F]{8}' | ForEach-Object { $_.Matches[0].Value })
        if ($hex.Count -ge 2 -and $hex[-2..-1] -contains '0x00000000') {
            $ok = Invoke-Elevated ('powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP RTCWAKE 1; ' +
                'powercfg /setdcvalueindex SCHEME_CURRENT SUB_SLEEP RTCWAKE 1; powercfg /setactive SCHEME_CURRENT')
            if (-not $ok) { $S.Msg.Enqueue(@('早上可能叫不醒電腦', '夜間睡眠已開啟，但「允許喚醒計時器」沒有打開。把開關關掉再開一次，確認視窗按「是」。')) }
        }
    }

    # 直接問 GitHub，列出本機版本之後的每一筆改動（不經過 update.ps1，免得順手傳 Telegram）
    function Get-Update {
        $repo = Read-Param $script:UpdateScript 'Repo'; $branch = Read-Param $script:UpdateScript 'Branch'
        $local = (Get-VersionLine).Sha
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $line = { param($c) "$("$($c.author.date)".Substring(0, 10))　$(($c.message -split "`n")[0])" }
        try {
            $c = Invoke-RestMethod "https://api.github.com/repos/$repo/commits/$branch" -TimeoutSec 15
            if ($c.sha -eq $local) { return @{ Kind = 'latest' } }
            $list = @()
            if ($local) {
                try { $list = @((Invoke-RestMethod "https://api.github.com/repos/$repo/compare/$local...$($c.sha)" -TimeoutSec 15).commits | ForEach-Object { & $line $_.commit }) } catch {}
            }
            if (-not $list) { $list = @(& $line $c.commit) }
            @{ Kind = 'new'; List = $list }
        } catch { @{ Kind = 'fail'; Err = $_.Exception.Message } }
    }

    function Invoke-Update([string]$Mode) {
        $before = (Get-VersionLine).Sha
        $done = Invoke-Script 'update.ps1' "$Mode -Quiet" 900   # 打卡進行中會等最多 10 分鐘
        $S.Upd = $null
        if ((Get-VersionLine).Sha -ne $before) { $S.Restart = $true; return }
        $S.Msg.Enqueue(@('版本沒有變', $(if ($done) { '原因請看「進階」裡的更新紀錄。' } else { '還在執行，稍後看「進階」裡的更新紀錄。' })))
    }

    # 設定頁要的資料。要開好幾個 powercfg，所以只在打開設定頁、切回視窗或改了設定時才讀
    function Get-SettingsState {
        $tele = [bool](Get-TaskRow 'TelegramCommands'); $ver = Get-VersionLine
        @{
            HasBot = Test-Path (Join-Path $script:Dir 'bot-config.ps1'); Tele = $tele; TeleRun = $tele -and (Test-ProcRunning 'telegram-commands\.ps1')
            Book = [bool](Get-TaskRow 'NightlyBook'); Auto = (Read-Setting 'AutoUpdate') -ne '0'   # 沒設定過就算開（預設）
            Sleep = [bool](Get-TaskRow 'NightSleep'); SleepAt = Get-SleepSetting 'SleepAt' '01:00'; WakeAt = Get-SleepSetting 'WakeAt' '07:00'
            Modern = $script:ModernStandby; Advice = @(Get-PowerAdvice); Version = $ver.Label
            CanRollback = (Test-Path (Join-Path $script:Dir 'data\backup')) -and (Test-Path (Join-Path $script:Dir 'data\backup-version.txt'))
        }
    }

    $online = $null; $wasWifi = $false; $stamp = $null; $runs = @(); $sig = ''
    while (-not $S.Stop) {
        try {
            $cmd = $null; $ran = 0
            while ($S.Cmd.TryDequeue([ref]$cmd)) {
                $name, $arg = $cmd -split ' ', 2
                switch ($name) {
                    'tele'  { Set-Telegram ($arg -eq '1') }
                    'book'  { Set-Book ($arg -eq '1') }
                    'sleep' { Set-Sleep ($arg -eq '1') }
                    'check' { $S.Upd = Get-Update }
                    'apply' { Invoke-Update '-Apply' }
                    'rollback' { Invoke-Update '-Rollback' }
                    'start' { Start-MonitorNow; Start-Sleep -Milliseconds 600 }
                    'stop'  { Stop-Monitor }
                    'net'   { $online = Test-Online; $S.Seq++ }
                    'qr'    { Open-PunchLogin }
                    'pw'    { Open-PunchLogin -Password }
                }
                $ran++; $S.Refresh = $true
            }
            $script:SSID = Read-Setting 'SSID'   # 設定頁可能剛改過
            $wifi = Get-WifiConnected
            if ($wifi -and -not $wasWifi) { $online = Test-Online }   # 剛連上才查一次，之後要按「檢查網路」
            $wasWifi = $wifi

            $next = foreach ($t in $PunchTasks) {
                $r = Get-TaskRow $t
                if ($r -and $r.Enabled -and $r.Next) { [pscustomobject]@{ At = $r.Next; Kind = $(if ($t -like 'PunchIn*') { '上班卡' } else { '下班卡' }) } }
            }
            # 打卡記錄只在檔案有變時重讀（一個月的 log 有幾百 KB）
            $files = @(Get-ChildItem "$script:PunchLogDir\*" -ErrorAction SilentlyContinue)
            $now = "$($files.Count) $(($files | Sort-Object LastWriteTime | Select-Object -Last 1).LastWriteTime.Ticks)"
            if ($now -ne $stamp) { $stamp = $now; $runs = @(Get-PunchRuns) }

            $S.State = @{ Ssid = $script:SSID; Wifi = $wifi; Online = $online; Monitor = (Test-MonitorRunning); Next = @($next | Sort-Object At)[0]; Runs = $runs }
            $new = "$wifi $online $($S.State.Monitor) $($S.State.Next.At) $stamp"
            $dirty = $new -ne $sig; $sig = $new
            if ($S.Refresh) { $S.Refresh = $false; $S.Set = Get-SettingsState; $dirty = $true }
        } catch { $S.Error = "$_"; $dirty = $true }
        $S.Done += $ran   # 出錯也要算做完，開關才會恢復可以按
        if ($dirty) { $S.Seq++ }
        [void]$S.Wake.WaitOne(3000)
    }
}

function Send-Cmd([string]$Name) { $S.Sent++; $S.Cmd.Enqueue($Name); [void]$S.Wake.Set() }

# ══════════════════════════════════════════════════════════════
# 把狀態畫到畫面上
# ══════════════════════════════════════════════════════════════

$KindText = @{ ok = '成功'; fail = '失敗'; test = '測試'; unknown = '未完成' }

function Format-When([datetime]$T) {
    $d = switch (($T.Date - (Get-Date).Date).Days) { -1 { '昨天' } 0 { '今天' } 1 { '明天' } default { $T.ToString('M/d') } }
    "$d $($T.ToString('HH:mm'))"
}

function Set-Status([string]$Color, [string]$Head, [string]$Sub, [string]$Fix, [string]$Action) {
    $ui.Dot.SetResourceReference([Windows.Shapes.Shape]::FillProperty, $Color)
    $ui.Headline.Text = $Head; $ui.Subline.Text = $Sub
    $ui.FixBtn.Content = $Fix; $ui.FixBtn.Tag = $Action
    $ui.FixBtn.Visibility = if ($Fix) { 'Visible' } else { 'Collapsed' }
}

$script:LoginAt = [datetime]::MinValue   # 按過重新登入之後，就不再提醒之前那次的登入過期
function Update-View {
    $st = $S.State
    if (-not $st) { return }
    $SSID = $st.Ssid
    $last = $st.Runs | Where-Object { $_.Kind -ne 'test' } | Select-Object -First 1
    $mon = if ($st.Monitor) { '監控執行中' } else { '監控已停止' }

    if (-not $st.Wifi) {
        Set-Status 'Crit' "沒有連上 $SSID" $(if ($st.Monitor) { '監控執行中，會自動重連' } else { '監控已停止，不會自動重連' }) '登入 WiFi' 'login'
    } elseif ($st.Online -eq $false) {
        Set-Status 'Warn' '已連上，但不能上網' "可能還沒登入 $SSID，$mon" '登入 WiFi' 'login'
    } elseif ($last.Info -match '登入過期' -and $last.Start -gt $script:LoginAt) {
        Set-Status 'Warn' '行動祕書登入過期' '重新登入後才能打卡' '重新登入' 'qr'
    } elseif (-not $st.Monitor) {
        Set-Status 'Warn' "已連上 $SSID" '監控已停止，斷線時不會自動重連' '啟動監控' 'start'
    } else {
        Set-Status 'Good' "已連上 $SSID" '可以上網，監控執行中' '' ''
    }
    $ui.MiMonitor.Content = if ($st.Monitor) { '停止監控' } else { '啟動監控' }

    $ui.LastText.Text = if ($last) { "上次　$(Format-When $last.Start)　$($KindText[$last.Kind])" } else { '' }
    $ui.NextText.Text = if ($st.Next) { "下次　$(Format-When $st.Next.At)　$($st.Next.Kind)" } else { '沒有預約打卡' }

    $ui.Runs.ItemsSource = @($st.Runs | ForEach-Object {
        $w = Format-When $_.Start
        [pscustomobject]@{ When = $w; Kind = $_.Kind; KindText = $KindText[$_.Kind]; Info = $_.Info; Shot = $_.Shot; HasShot = [bool]$_.Shot; Detail = $_.Detail; Label = "$w $($KindText[$_.Kind]) $($_.Info)" }
    })
    $ui.Empty.Visibility = if ($st.Runs) { 'Collapsed' } else { 'Visible' }
    Update-Day
}

# 今天 0–24 點的時間軸：實心點是打過的卡，空心圈是預約，細線是現在
function Update-Day {
    $c = $ui.Day; $w = $c.ActualWidth
    $c.Children.Clear()
    if ($w -lt 50) { return }
    $x = { param([datetime]$t) $t.TimeOfDay.TotalHours / 24 * $w }
    $add = {
        param($el, [double]$left, [double]$top, [string]$fill, [string]$stroke)
        if ($fill)   { $el.SetResourceReference([Windows.Shapes.Shape]::FillProperty, $fill) }
        if ($stroke) { $el.SetResourceReference([Windows.Shapes.Shape]::StrokeProperty, $stroke) }
        [Windows.Controls.Canvas]::SetLeft($el, $left); [Windows.Controls.Canvas]::SetTop($el, $top); [void]$c.Children.Add($el)
    }
    $bar = { param($len) New-Object Windows.Shapes.Rectangle -Property @{ Width = [Math]::Max(0, $len); Height = 3; RadiusX = 1.5; RadiusY = 1.5 } }
    $nowX = & $x (Get-Date)
    & $add (& $bar $w) 0 13 'Line'
    $past = & $bar $nowX; $past.Opacity = 0.45; & $add $past 0 13 'Accent'
    foreach ($h in 0, 6, 12, 18, 24) {
        $t = New-Object Windows.Controls.TextBlock -Property @{ Text = "$h"; FontSize = 11; Width = 30 }
        $t.TextAlignment = if ($h -eq 0) { 'Left' } elseif ($h -eq 24) { 'Right' } else { 'Center' }
        $t.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'Text3')
        [Windows.Controls.Canvas]::SetLeft($t, $(if ($h -eq 0) { 0 } elseif ($h -eq 24) { $w - 30 } else { $h / 24 * $w - 15 })); [Windows.Controls.Canvas]::SetTop($t, 28)
        [void]$c.Children.Add($t)
    }
    & $add (New-Object Windows.Shapes.Rectangle -Property @{ Width = 1.5; Height = 17 }) ($nowX - 0.75) 6 'Text2'
    $today = (Get-Date).Date
    $color = @{ ok = 'Good'; fail = 'Crit'; unknown = 'Warn' }
    foreach ($r in $S.State.Runs) {
        if ($r.Start.Date -ne $today -or $r.Kind -eq 'test') { continue }
        $e = New-Object Windows.Shapes.Ellipse -Property @{ Width = 11; Height = 11; ToolTip = "$($r.Start.ToString('HH:mm')) $($KindText[$r.Kind])" }
        & $add $e ((& $x $r.Start) - 5.5) 9 $color[$r.Kind]
    }
    $n = $S.State.Next
    if ($n -and $n.At.Date -eq $today) {
        $e = New-Object Windows.Shapes.Ellipse -Property @{ Width = 12; Height = 12; StrokeThickness = 2; ToolTip = "預約 $($n.At.ToString('HH:mm')) $($n.Kind)" }
        & $add $e ((& $x $n.At) - 6) 8.5 'Bg' 'Accent'
    }
}

# ══════════════════════════════════════════════════════════════
# 確認與說明視窗
# ══════════════════════════════════════════════════════════════

function Show-Dialog([string]$Title, [string]$Text, [string]$Cancel = '知道了', [string]$Ok = '', [scriptblock]$OnOk = $null) {
    $ui.DlgTitle.Text = $Title; $ui.DlgText.Text = $Text; $ui.DlgCancel.Content = $Cancel; $ui.DlgOk.Content = $Ok
    $ui.DlgOk.Visibility = if ($Ok) { 'Visible' } else { 'Collapsed' }
    $script:OnOk = $OnOk
    $script:Back = [Windows.Input.Keyboard]::FocusedElement
    $ui.Over.Visibility = 'Visible'
    [void]$ui.DlgCancel.Focus()   # 預設停在取消，誤按 Enter 不會真的打卡
}
function Hide-Dialog { $ui.Over.Visibility = 'Collapsed'; if ($script:Back) { [void]$script:Back.Focus() } }

$ui.DlgCancel.Add_Click({ Hide-Dialog })
$ui.DlgOk.Add_Click({ Hide-Dialog; if ($script:OnOk) { & $script:OnOk } })

# ══════════════════════════════════════════════════════════════
# 操作
# ══════════════════════════════════════════════════════════════

$script:Punch = $null
function Start-Punch {
    $script:Punch = Start-Process powershell.exe -WindowStyle Normal -PassThru -ArgumentList "-ExecutionPolicy Bypass -File `"$script:CheckinScript`""
    $script:PunchAt = Get-Date
    $ui.PunchBtn.IsEnabled = $false; $ui.PunchBtn.Content = '打卡中…'
}
function Start-Login { Start-Process powershell.exe -WindowStyle Normal -ArgumentList "-ExecutionPolicy Bypass -File `"$script:LoginScript`"" }

function Invoke-Action([string]$Name) {
    switch ($Name) {
        'login' { Start-Login }
        { $_ -in 'qr', 'pw' } { $script:LoginAt = Get-Date; Send-Cmd $Name; Update-View }
        'net'   { $ui.Subline.Text = '正在檢查網路…'; Send-Cmd 'net' }
        default { $ui.Subline.Text = if ($Name -eq 'start') { '正在啟動監控…' } else { '正在停止監控…' }; Send-Cmd $Name }
    }
}

$ui.PunchBtn.Add_Click({
    if (Test-ProcRunning 'auto-checkin-v2\.ps1(?!.*-Open)') { Show-Dialog '正在打卡' '已經有一筆打卡在進行，約 1–2 分鐘會完成。'; return }
    Show-Dialog '現在打卡？' "會送出 $(Get-Date -Format 'HH:mm') 的打卡，送出後不能取消。" '取消' '打卡' { Start-Punch }
})
$ui.FixBtn.Add_Click({ Invoke-Action $this.Tag })

$script:MoreClosed = [datetime]::MinValue
$ui.More.Add_Closed({ $script:MoreClosed = Get-Date })
$ui.MoreBtn.Add_Click({
    if (((Get-Date) - $script:MoreClosed).TotalMilliseconds -lt 250) { return }   # 開著時再按一次是關掉，不要馬上又打開
    $ui.More.IsOpen = $true; [void]$ui.MiLogin.Focus()
})
$ui.MoreItems.Add_PreviewKeyDown({ if ($_.Key -eq 'Escape') { $ui.More.IsOpen = $false; [void]$ui.MoreBtn.Focus(); $_.Handled = $true } })
foreach ($p in @{ MiLogin = 'login'; MiNet = 'net'; MiQr = 'qr'; MiPw = 'pw' }.GetEnumerator()) {
    $ui[$p.Key].Tag = $p.Value
    $ui[$p.Key].Add_Click({ $ui.More.IsOpen = $false; Invoke-Action $this.Tag })
}
$ui.MiMonitor.Add_Click({ $ui.More.IsOpen = $false; Invoke-Action $(if ($S.State.Monitor) { 'stop' } else { 'start' }) })
$ui.Runs.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent, [Windows.RoutedEventHandler]{
    $r = $_.OriginalSource.Tag
    $script:Shot = $r.Shot
    Show-Dialog "$($r.When)　$($r.KindText)" $r.Detail '關閉' $(if ($r.Shot) { '看截圖' }) { if (Test-Path $script:Shot) { Start-Process $script:Shot } }
})
$ui.Day.Add_SizeChanged({ if ($S.State) { Update-Day } })

# ══════════════════════════════════════════════════════════════
# 設定頁
# ══════════════════════════════════════════════════════════════

$Fields = [ordered]@{ PPoll = 'PollInterval'; PEvent = 'EventSleep'; PDebounce = 'DebounceSec'; PMaxLog = 'MaxLogKB' }
$script:Filling = $false   # 程式自己在填選單時，不要當成使用者改了選項

function Show-Page([bool]$Set) {
    $on, $off = if ($Set) { $ui.Settings, $ui.Home } else { $ui.Home, $ui.Settings }
    $off.Visibility = 'Collapsed'; $on.Visibility = 'Visible'
    $ui.BackBtn.Visibility = if ($Set) { 'Visible' } else { 'Collapsed' }
    foreach ($n in 'Brand', 'SetBtn', 'MoreBtn') { $ui[$n].Visibility = if ($Set) { 'Collapsed' } else { 'Visible' } }
    if ([Windows.SystemParameters]::ClientAreaAnimation) {   # 設定從右邊進來，返回時原路回去
        $t = New-Object Windows.Media.TranslateTransform; $on.RenderTransform = $t
        $a = New-Object Windows.Media.Animation.DoubleAnimation $(if ($Set) { 20 } else { -20 }), 0, ([TimeSpan]::FromMilliseconds(170))
        $a.EasingFunction = New-Object Windows.Media.Animation.CubicEase
        $t.BeginAnimation([Windows.Media.TranslateTransform]::XProperty, $a)
    }
    if ($Set) {
        $script:Filling = $true
        # WiFi 名稱只給選、不給打：打錯一個字監控就連不上了。以前手動改過的值也留在清單裡
        $cur = Read-Setting 'SSID'
        $ui.PSsid.ItemsSource = @(@('guest_tung', $cur) | Where-Object { $_ } | Select-Object -Unique); $ui.PSsid.SelectedItem = $cur
        foreach ($k in $Fields.Keys) { $ui[$k].Text = Read-Setting $Fields[$k] }
        $script:Filling = $false
        $ui.SaveMsg.Text = ''
        Update-Settings; $S.Refresh = $true; [void]$S.Wake.Set()
        [void]$ui.BackBtn.Focus()
    } else { [void]$ui.SetBtn.Focus() }
}

function Get-HalfHours([string]$From, [int]$Count) { 0..($Count - 1) | ForEach-Object { ([datetime]"2000-01-01 $From").AddMinutes(30 * $_).ToString('HH:mm') } }

function Update-Settings {
    $q = $S.Set; $idle = $S.Sent -eq $S.Done
    foreach ($n in 'TeleSw', 'BookSw', 'AutoSw', 'SleepSw', 'SleepAt', 'WakeAt', 'Check', 'Apply', 'Rollback') { $ui[$n].IsEnabled = $idle -and $q }
    if (-not $q) { return }
    $script:Filling = $true
    if ($idle) {   # 還在處理時別把開關撥回去
        $ui.TeleSw.IsChecked = $q.Tele; $ui.BookSw.IsChecked = $q.Book; $ui.AutoSw.IsChecked = $q.Auto; $ui.SleepSw.IsChecked = $q.Sleep
        $ui.SleepAt.ItemsSource = @(@(Get-HalfHours '21:00' 13) + $q.SleepAt | Select-Object -Unique); $ui.SleepAt.SelectedItem = $q.SleepAt
        $ui.WakeAt.ItemsSource  = @(@(Get-HalfHours '05:00' 11) + $q.WakeAt  | Select-Object -Unique); $ui.WakeAt.SelectedItem  = $q.WakeAt
        $ui.Check.Content = '檢查更新'; $ui.Apply.Content = '立即更新'; $ui.Rollback.Content = '還原上一版'
    }
    $script:Filling = $false
    $ui.TeleSw.Visibility = if ($q.HasBot) { 'Visible' } else { 'Collapsed' }
    $ui.TeleSetup.Visibility = if ($q.HasBot) { 'Collapsed' } else { 'Visible' }
    $ui.TeleSub.Text = if (-not $q.HasBot) { '設定好才能用 /punch 等指令和收通知' }
                       elseif (-not $q.Tele) { '傳指令不會有反應，已預約的卡照樣會打' }
                       elseif ($q.TeleRun) { '正在接收 /punch、/status 等指令' } else { '還沒啟動，登入後或一小時內會自動啟動' }
    $ui.BookSub.Text = if ($q.Book) { '每晚 21:00 預約隔天的卡' } else { '改用 /punch 打卡，或用 /in、/off 預約' }
    $ui.AutoSub.Text = if ($q.Auto) { '每天 09:00 檢查，有新版就安裝' } else { '有新版只傳 Telegram 通知，回 /update 才安裝' }
    $ui.SleepSub.Text = if (-not $q.Modern) { '這台睡著後常叫不醒、打不了卡，不建議開' }
                        elseif ($q.Sleep) { '閒置 10 分鐘就睡，值班夜不睡' } else { '電腦不會自己睡' }
    $ui.SleepSub.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $(if (-not $q.Modern -and $q.Sleep) { 'Warn' } else { 'Text2' }))
    $bad = @($q.Advice | Where-Object { $_[0] -eq 'warn' } | ForEach-Object { $_[1] })
    $ui.PowerSub.Text = if ($bad) { $bad -join "`n" } else { '都設好了，插著電就能準時打卡' }
    $ui.PowerSub.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $(if ($bad) { 'Warn' } else { 'Text2' }))
    $ui.VerSub.Text = $q.Version
    $ui.Rollback.Visibility = if ($q.CanRollback) { 'Visible' } else { 'Collapsed' }
    $u = $S.Upd
    $ui.NewBox.Visibility = if ($u) { 'Visible' } else { 'Collapsed' }
    if ($u) {
        $ui.Apply.Visibility = if ($u.Kind -eq 'new') { 'Visible' } else { 'Collapsed' }
        $ui.NewHead.Text = @{ latest = '已經是最新版'; new = '有新版'; fail = '連不上 GitHub' }[$u.Kind]
        $ui.NewText.Text = "$(if ($u.Kind -eq 'new') { $u.List -join "`n" } else { $u.Err })"
        $ui.NewText.Visibility = if ($ui.NewText.Text) { 'Visible' } else { 'Collapsed' }
    }
}

function Update-Logs {
    foreach ($p in @(@('MonLog', $script:LogFile, 100), @('UpdLog', (Join-Path $script:Dir 'data\update.log'), 30))) {
        $t = if (Test-Path $p[1]) { (Get-Content $p[1] -Encoding UTF8 -Tail $p[2] -ErrorAction SilentlyContinue) -join "`r`n" } else { '還沒有紀錄' }
        if ($ui[$p[0]].Text -ne $t) { $ui[$p[0]].Text = $t; $ui[$p[0]].ScrollToEnd() }
    }
}

# 送出一個設定變更；做完之前相關開關都先不能按
function Send-Setting([string]$Cmd) { Send-Cmd $Cmd; Update-Settings }

$ui.SetBtn.Add_Click({ Show-Page $true })
$ui.BackBtn.Add_Click({ Show-Page $false })
$win.Add_Activated({ if ($ui.Settings.IsVisible) { $S.Refresh = $true; [void]$S.Wake.Set() } })   # 從 Windows 設定切回來時重讀
$win.Add_PreviewKeyDown({ if ($_.Key -eq 'Escape' -and $ui.Settings.IsVisible -and -not $ui.Over.IsVisible -and -not $ui.SleepAt.IsDropDownOpen -and -not $ui.WakeAt.IsDropDownOpen -and -not $ui.PSsid.IsDropDownOpen) { Show-Page $false; $_.Handled = $true } })

$ui.TeleSetup.Add_Click({ Start-Process powershell.exe -ArgumentList "-ExecutionPolicy Bypass -File `"$(Join-Path $script:Dir 'setup-telegram.ps1')`"" })   # 要貼金鑰，所以開看得到的視窗
$ui.TeleSw.Add_Click({ Send-Setting "tele $([int]$this.IsChecked)" })
$ui.BookSw.Add_Click({ Send-Setting "book $([int]$this.IsChecked)" })
$ui.AutoSw.Add_Click({
    try { Write-Setting 'AutoUpdate' "$([int]$this.IsChecked)" } catch { Show-Dialog '沒有儲存' $_.Exception.Message }
    $S.Refresh = $true; [void]$S.Wake.Set()
})
$ui.SleepSw.Add_Click({
    if ($this.IsChecked -and -not $S.Set.Modern) {
        $this.IsChecked = $false
        Show-Dialog '不建議開啟夜間睡眠' '這台電腦睡著後網路會斷、程式全停，常常叫不醒或醒了又睡回去，早上就打不了卡。' '不開' '還是要開' { $ui.SleepSw.IsChecked = $true; Send-Setting 'sleep 1' }
        return
    }
    Send-Setting "sleep $([int]$this.IsChecked)"
})
$onTime = {
    if ($script:Filling) { return }
    $a = $ui.SleepAt.SelectedItem; $b = $ui.WakeAt.SelectedItem
    # 至少隔 3 小時：離起床 2 小時內就不睡了，太短等於沒睡
    if (((([TimeSpan]$b) - ([TimeSpan]$a)).TotalMinutes + 1440) % 1440 -lt 180) { Update-Settings; Show-Dialog '時間太近' '睡和醒至少要隔 3 小時。'; return }
    try { Write-Setting 'SleepAt' $a; Write-Setting 'WakeAt' $b } catch { Show-Dialog '沒有儲存' $_.Exception.Message; return }
    if ($S.Set.Sleep) { Send-Setting 'sleep 1' } else { $S.Refresh = $true; [void]$S.Wake.Set() }   # 開著的話要用新時間重新註冊
}
$ui.SleepAt.Add_SelectionChanged($onTime); $ui.WakeAt.Add_SelectionChanged($onTime)
$ui.PowerOpen.Add_Click({ Start-Process 'ms-settings:powersleep' })

$ShiftCsv = Join-Path $script:Dir 'data\shifts.csv'
$ui.ShiftEdit.Add_Click({
    if (-not (Test-Path $ShiftCsv)) {
        New-Item -ItemType Directory -Force (Split-Path $ShiftCsv) | Out-Null
        [IO.File]::WriteAllText($ShiftCsv, "# 排班表：一行一天，格式「日期,班別代碼」，例如 2026-12-01,9076`r`n", (New-Object Text.UTF8Encoding $true))
    }
    Start-Process notepad.exe -ArgumentList "`"$ShiftCsv`""
})
$ui.ShiftHelp.Add_Click({
    Show-Dialog '讓 Claude Code 幫你填班表' (@(
        '1. 打開醫院系統的 OF00 班表，切到要填的月份。'
        '2. 按 Win + Shift + S 截圖，整個月的日期和班別代碼都要清楚入鏡。'
        '3. 在這個資料夾開 Claude Code，貼上截圖和提示詞送出。'
        '4. 對照截圖，檢查它列出的日期。'
        ''
        '9076 全天班、908 值班隔天中午下班、906 值班隔天早上下班、100／102 不用打卡。') -join "`n") '關閉' '複製提示詞' {
        [Windows.Clipboard]::SetText("附圖是我的 OF00 班表截圖。請把每一天的日期和班別代碼寫進 $ShiftCsv ，" +
            '格式一行一天「yyyy-MM-dd,代碼」，例如 2026-12-01,9076。' +
            '檔案裡已經有的日期就用截圖的覆蓋，其他行（包含 # 開頭的說明）不要動，檔案要存成 UTF-8 with BOM。' +
            '寫完列出你填了哪些日期和代碼讓我核對，看不清楚的格子要明講，不要用猜的。')
        $ui.BookSub.Text = '提示詞已複製，貼到 Claude Code 就好'
    }
})

$ui.Check.Add_Click({ $this.Content = '檢查中…'; Send-Setting 'check' })
$ui.Apply.Add_Click({ $this.Content = '更新中…'; Send-Setting 'apply' })
$ui.Rollback.Add_Click({ Show-Dialog '還原上一版？' '還原後，現在這一版不會再自動安裝。' '取消' '還原' { $ui.Rollback.Content = '還原中…'; Send-Setting 'rollback' } })

$ui.AdvBtn.Add_Click({
    $open = $ui.Adv.Visibility -ne 'Visible'
    $ui.Adv.Visibility = if ($open) { 'Visible' } else { 'Collapsed' }
    $ui.AdvArrow.Text = [string][char]$(if ($open) { 0xE70E } else { 0xE70D })
    if ($open) { Update-Logs; $ui.AdvBtn.BringIntoView() }
})
$ui.SaveBtn.Add_Click({
    # 寫壞了監控腳本會整個跑不起來，先擋掉空白和非數字
    $color = 'Crit'
    if (-not $ui.PSsid.SelectedItem -or ($Fields.Keys | Where-Object { $ui[$_].Text -notmatch '^[1-9]\d*$' })) { $ui.SaveMsg.Text = '沒有儲存：秒數和 KB 要填正整數' }
    else {
        try {
            Write-Setting 'SSID' $ui.PSsid.SelectedItem
            foreach ($k in $Fields.Keys) { Write-Setting $Fields[$k] $ui[$k].Text }
            $ui.SaveMsg.Text = '已儲存，監控幾秒內會套用'; $color = 'Good'; [void]$S.Wake.Set()
        } catch { $ui.SaveMsg.Text = "沒有儲存：$($_.Exception.Message)" }
    }
    $ui.SaveMsg.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $color)
})

# 更新或退版成功後，開一份新的面板再關掉自己。不能用 -WindowStyle Hidden：Windows 會把「隱藏」套到新面板上，開了卻看不見
function Restart-Panel {
    try {
        Start-Process "$env:SystemRoot\System32\conhost.exe" -ErrorAction Stop -ArgumentList "--headless powershell.exe -ExecutionPolicy Bypass -File `"$(Join-Path $script:Dir 'wifi-dashboard.ps1')`""
        $win.Close()
    } catch { Show-Dialog '更新完成' '關掉面板再打開，就會看到新版。' }   # 開不起來就不關自己，免得什麼都不見
}

# ══════════════════════════════════════════════════════════════
# 啟動
# ══════════════════════════════════════════════════════════════

$win.Add_SourceInitialized({ Set-TitleBar })
Set-Theme (Test-Dark)

$ps = [PowerShell]::Create().AddScript($Worker).AddArgument($S).AddArgument($script:Dir)
[void]$ps.BeginInvoke()

$script:Seen = 0; $script:Tick = 0
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(300)
$timer.Add_Tick({
    if ($S.Seq -ne $script:Seen) { $script:Seen = $S.Seq; Update-View; if ($ui.Settings.IsVisible) { Update-Settings } }
    $m = $null
    if ($ui.Over.Visibility -ne 'Visible' -and $S.Msg.TryDequeue([ref]$m)) { Show-Dialog $m[0] $m[1] }
    # 打卡視窗做完會停在「按任意鍵結束」，所以有結果就算打完，不等視窗關掉
    if ($script:Punch -and ($script:Punch.HasExited -or ($S.State.Runs | Where-Object { $_.Start -gt $script:PunchAt -and $_.Kind -ne 'unknown' }))) { $script:Punch = $null; $ui.PunchBtn.IsEnabled = $true; $ui.PunchBtn.Content = '立即打卡'; [void]$S.Wake.Set() }
    if ($S.Restart) { $S.Restart = $false; Restart-Panel; return }
    if (++$script:Tick % 10 -eq 0) {
        if ($ui.Adv.IsVisible) { Update-Logs }
        $d = Test-Dark; if ($d -ne $script:Dark) { Set-Theme $d }
        if ($script:Tick % 200 -eq 0) { Update-View }   # 每分鐘讓時間軸和「今天／明天」跟上
    }
})
$timer.Start()
$win.Add_Closed({ $timer.Stop(); $S.Stop = $true; [void]$S.Wake.Set() })

[void]$win.ShowDialog()
