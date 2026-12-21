#requires -Version 5.1
[CmdletBinding()]
param([switch]$Check, [switch]$SelfTest)
Set-StrictMode -Version 3
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$exe = Join-Path $PSScriptRoot 'vodka.exe'
$ini = Join-Path $PSScriptRoot 'motion.ini'
$vr = Join-Path $PSScriptRoot 'vr.ini'
$gameFile = Join-Path $PSScriptRoot 'game-path.txt'

function Read-Option([string]$Path, [string]$Key, [string]$Default) {
    $value = $Default
    foreach ($line in [IO.File]::ReadAllLines($Path, $utf8)) {
        if ($line -match ('^\s*' + [regex]::Escape($Key) + '\s*=\s*([^#;]+)')) {
            $value = $Matches[1].Trim()
        }
    }
    return $value
}

function Save-Options([string]$Path, [hashtable]$Values) {
    $seen = @{}
    $lines = [Collections.Generic.List[string]]::new()
    foreach ($line in [IO.File]::ReadAllLines($Path, $utf8)) {
        if ($line -match '^\s*([a-zA-Z0-9_]+)\s*=[^#;]*(.*)$' -and $Values.ContainsKey($Matches[1])) {
            $key = $Matches[1]
            $seen[$key] = $true
            $lines.Add(("$key=" + $Values[$key] + ' ' + $Matches[2]).TrimEnd())
        } else { $lines.Add($line) }
    }
    foreach ($key in $Values.Keys) {
        if (!$seen.ContainsKey($key)) { $lines.Add("$key=" + $Values[$key]) }
    }
    $temp = $Path + '.' + [Guid]::NewGuid().ToString('N')
    [IO.File]::WriteAllLines($temp, $lines.ToArray(), $utf8)
    [IO.File]::Replace($temp, $Path, $Path + '.previous')
}

function Show-GripEditor([switch]$Verify) {
    $dialog = [Windows.Window]::new()
    $dialog.Title = 'VRodka  /  Grip alignment'
    $dialog.Width = 526
    $dialog.SizeToContent = 'Height'
    $dialog.WindowStartupLocation = 'CenterOwner'
    $dialog.ResizeMode = 'NoResize'
    $dialog.Background = $window.Background
    $dialog.Foreground = $window.Foreground
    $dialog.FontSize = 14
    if (!$Verify) { $dialog.Owner = $window }
    $panel = [Windows.Controls.StackPanel]::new()
    $panel.Margin = '24'
    $dialog.Content = $panel
    $help = [Windows.Controls.TextBlock]::new()
    $help.Text = 'Adjust one field at a time. Positive values move or turn in the direction shown. Set a field to 0 to restore its original alignment.'
    $help.TextWrapping = 'Wrap'
    $help.Margin = '0,0,0,14'
    $null = $panel.Children.Add($help)
    $keys = [ordered]@{
        right_mm = 'Right (mm)'
        up_mm = 'Up (mm)'
        forward_mm = 'Forward (mm)'
        yaw_deg = 'Turn left (deg)'
        pitch_deg = 'Tilt up (deg)'
        roll_deg = 'Clockwise (deg)'
    }
    $boxes = @{}
    $bounds = @{}
    $heads = @('Left hand','Right hand','Weapon')
    $prefix = @('left','right','weapon')
    foreach ($row in (@('') + @($keys.Keys))) {
        $strip = [Windows.Controls.StackPanel]::new()
        $strip.Orientation = 'Horizontal'
        $name = [Windows.Controls.TextBlock]::new()
        $name.Width = 155
        $name.VerticalAlignment = 'Center'
        if ($row) { $name.Text = $keys[$row] }
        $null = $strip.Children.Add($name)
        foreach ($i in 0..2) {
            if (!$row) {
                $cell = [Windows.Controls.TextBlock]::new()
                $cell.Text = $heads[$i]
                $cell.Foreground = $ui.Play.Background
                $cell.FontWeight = 'SemiBold'
            } else {
                $field = $prefix[$i] + '_grip_' + $row
                $cell = [Windows.Controls.TextBox]::new()
                $cell.Text = Read-Option $ini $field '0'
                $cell.Padding = '6,4'
                $cell.MaxLength = 10
                $cell.TextAlignment = 'Center'
                $boxes[$field] = $cell
                $bounds[$field] = if ($row.EndsWith('_mm')) { @(60,60,40)[$i] } else { @(30,30,10)[$i] }
            }
            $cell.Width = 92
            $cell.Margin = '4,4,4,4'
            $null = $strip.Children.Add($cell)
        }
        $null = $panel.Children.Add($strip)
    }
    $tip = [Windows.Controls.TextBlock]::new()
    $tip.Margin = '0,12,0,14'
    $tip.Foreground = $ui.Status.Foreground
    $tip.TextWrapping = 'Wrap'
    $tip.Text = 'Hand limits are +/-60 mm and 30 degrees. Weapon limits are +/-40 mm and 10 degrees. One weapon adjustment applies to all supported items.'
    $null = $panel.Children.Add($tip)
    $buttons = [Windows.Controls.Primitives.UniformGrid]::new()
    $buttons.Columns = 3
    $reset, $cancel, $save = foreach ($caption in 'Reset all','Cancel','Save grips') {
        $btn = [Windows.Controls.Button]::new()
        $btn.Style = $window.Resources[[Windows.Controls.Button]]
        $btn.Content = $caption
        $btn.Margin = '3'
        $null = $buttons.Children.Add($btn)
        $btn
    }
    $save.Background = $ui.Play.Background
    $save.Foreground = $ui.Play.Foreground
    $null = $panel.Children.Add($buttons)
    $reset.Add_Click({ foreach ($box in $boxes.Values) { $box.Text = '0' } })
    $cancel.Add_Click({ $dialog.DialogResult = $false })
    $save.Add_Click({
        $values = @{}
        foreach ($field in $boxes.Keys) {
            $inputValue = $boxes[$field].Text.Trim().Replace(',','.')
            $limit = $bounds[$field]
            if ($inputValue -notmatch '^[+-]?\d+(\.\d+)?$' -or [math]::Abs([double]$inputValue) -gt $limit) {
                $tip.Text = "Use a number between -$limit and $limit in the selected box."
                $null = $boxes[$field].Focus()
                $boxes[$field].SelectAll()
                return
            }
            $values[$field] = $inputValue
        }
        try {
            Save-Options $ini $values
            $dialog.DialogResult = $true
        } catch { $tip.Text = $_.Exception.Message }
    })
    if ($Verify) {
        if ($boxes.Count -ne 18 -or $bounds.weapon_grip_yaw_deg -ne 10) { throw 'Grip layout check failed.' }
        $dialog.Close()
    } else { $null = $dialog.ShowDialog() }
}

function Get-GameFile {
    if (![IO.File]::Exists($gameFile)) { throw 'Set the game location in the launcher.' }
    $path = [IO.File]::ReadAllText($gameFile, $utf8).Trim().Trim('"')
    if ($path -notmatch '^[A-Za-z]:\\.+\.exe$' -or ![IO.File]::Exists($path) -or $path -eq $exe) {
        throw 'Game executable unavailable. Use Change game to locate it again.'
    }
    return $path
}

$engines = @()
if (Test-Path -LiteralPath "$PSScriptRoot\dlss\nvngx_dlss.dll") { $engines += 'DLSS' }
if ((Test-Path -LiteralPath "$PSScriptRoot\fsr\amd_fidelityfx_upscaler_dx12.dll") -and
    (Test-Path -LiteralPath "$PSScriptRoot\fsr\amd_fidelityfx_loader_dx12.dll")) { $engines += 'FSR' }
if (Test-Path -LiteralPath "$PSScriptRoot\xess\libxess.dll") { $engines += 'XeSS' }
if (!$engines.Count -or ![IO.File]::Exists($exe)) {
    throw 'Runtime missing. Run the installer from a fully extracted VRodka package.'
}
$engine = Read-Option $vr 'launcher_upscaler' ''
if ($engine -notin $engines) {
    $engine = $engines[0]
    if ('FSR' -in $engines -and !(Get-Item -LiteralPath "$env:SystemRoot\System32\nvapi64.dll" -ErrorAction SilentlyContinue)) {
        $engine = 'FSR'
    }
}
$stereo = Read-Option $vr 'launcher_geometry' '0'
if (!$Check -or $SelfTest) {
    Add-Type -AssemblyName PresentationFramework
    Add-Type -AssemblyName PresentationCore
    Add-Type -AssemblyName WindowsBase
    [xml]$layout = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        Title="VRodka  /  Preview 1" Width="560" Height="662" MinWidth="520" MinHeight="460"
        WindowStartupLocation="CenterScreen" Background="#11151B" Foreground="#F6FAFF"
        FontFamily="Segoe UI" FontSize="14" UseLayoutRounding="True">
    <Window.Resources>
        <Style TargetType="TextBlock">
            <Setter Property="TextWrapping" Value="Wrap"/>
        </Style>
        <Style TargetType="CheckBox">
            <Setter Property="Foreground" Value="#F6FAFF"/>
            <Setter Property="Margin" Value="0,6,0,6"/>
            <Setter Property="VerticalContentAlignment" Value="Center"/>
        </Style>
        <Style TargetType="Button">
            <Setter Property="Background" Value="#2C3745"/>
            <Setter Property="Foreground" Value="#F1F7FE"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Padding" Value="12,8"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border Name="Box" CornerRadius="6" Padding="{TemplateBinding Padding}"
                                Background="{TemplateBinding Background}">
                            <ContentPresenter VerticalAlignment="Center" HorizontalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Box" Property="Opacity" Value="0.82"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="Box" Property="Opacity" Value="0.66"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>
    <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
      <StackPanel Margin="28,22,28,26">
        <DockPanel>
          <TextBlock DockPanel.Dock="Right" VerticalAlignment="Center" Foreground="#93A7BD"
                     FontSize="13" Text="OPENXR    /    PREVIEW 01"/>
          <StackPanel Orientation="Horizontal">
            <Path Stroke="#52E2BC" StrokeThickness="3" Margin="0,0,12,0" VerticalAlignment="Center"
                  Data="M 2,8 Q 2,2 9,2 L 31,2 Q 38,2 38,8 L 38,16 Q 38,22 32,22 L 28,22 Q 24,22 22,18 Q 20,14 18,18 Q 16,22 12,22 L 8,22 Q 2,22 2,16 Z M 9,11 L 15,11 M 25,11 L 31,11"/>
            <TextBlock FontSize="32" FontWeight="SemiBold"><Run Foreground="#52E2BC">VR</Run><Run>odka</Run></TextBlock>
          </StackPanel>
        </DockPanel>
        <TextBlock Foreground="#A1B3C9" Margin="0,5,0,20" Text="VODKA 0.8.1    /    1080p    /    60 fps target"/>
        <TextBlock Text="Controls" FontSize="16" FontWeight="SemiBold"/>
        <Border Background="#1E2631" CornerRadius="9" Padding="16,13" Margin="0,8,0,18">
          <StackPanel>
            <RadioButton Name="Basic" GroupName="Mode" Foreground="#FFFFFF" FontWeight="SemiBold"
              VerticalContentAlignment="Center" Content="Baseline"/>
            <TextBlock Margin="19,2,0,12" Foreground="#ACBED2" Text="Head tracking with gamepad controls."/>
            <RadioButton Name="Motion" GroupName="Mode" Foreground="#FFFFFF" FontWeight="SemiBold"
              VerticalContentAlignment="Center" Content="Motion"/>
            <TextBlock Margin="19,2,0,7" Foreground="#ACBED2" Text="Tracked hands and arms. Right grip aims. Trigger fires."/>
            <StackPanel Name="Experiments" Margin="19,0,0,0">
              <CheckBox Name="Geometry" Content="Geometric stereo and seated lean"/>
              <CheckBox Name="Contact" Content="Hand contact with visible surfaces"/>
            </StackPanel>
          </StackPanel>
        </Border>
        <DockPanel>
            <ComboBox Name="Engine" DockPanel.Dock="Right" Width="132" Height="32" VerticalContentAlignment="Center"/>
            <TextBlock Text="Upscaler" FontSize="16" FontWeight="SemiBold" VerticalAlignment="Center"/>
        </DockPanel>
        <UniformGrid Rows="1" Columns="3" Margin="0,18,0,16">
            <Button Name="Grip" Margin="0,0,6,0" Content="Edit grips"/>
            <Button Name="Game" Margin="3,0,3,0" Content="Change game"/>
            <Button Name="Folder" Margin="6,0,0,0" Content="Open folder"/>
        </UniformGrid>
        <TextBlock Foreground="#ACBED2" Text="Connect the headset and wake both controllers before starting. Press End to recenter or Ctrl+End to return to Baseline."/>
        <TextBlock Name="Status" Margin="0,10,0,12" Foreground="#EFBE6C"/>
        <Button Name="Play" Padding="12,12" Background="#52E2BC" Foreground="#0B2420"
          FontWeight="SemiBold" FontSize="16" Content="Start VR"/>
      </StackPanel>
    </ScrollViewer>
</Window>
'@
    $window = [Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($layout))
    $ui = @{}
    foreach ($id in 'Basic','Motion','Experiments','Geometry','Contact','Engine','Grip','Game','Folder','Status','Play') {
        $ui[$id] = $window.FindName($id)
        if (!$ui[$id]) { throw "Missing launcher control $id" }
    }
    $ui.Engine.ItemsSource = [string[]]$engines
    $ui.Engine.SelectedItem = $engine
    $ui.Geometry.IsChecked = $stereo -eq '1'
    $ui.Contact.IsChecked = (Read-Option $vr 'world_contact' '0') -eq '1' -and (Read-Option $vr 'touch' '0') -eq '1'
    $refresh = {
        $ui.Experiments.IsEnabled = [bool]$ui.Motion.IsChecked
        $ui.Experiments.Opacity = if ($ui.Motion.IsChecked) { 1.0 } else { 0.5 }
        $ui.Status.Text = if ($ui.Motion.IsChecked -and $ui.Geometry.IsChecked) {
            'Alternate eyes may show judder during fast movement.'
        } else { 'Experimental build. Start with Baseline for your first session.' }
    }
    $ui.Motion.Add_Checked($refresh)
    $ui.Basic.Add_Checked($refresh)
    if ((Read-Option $ini 'mode' 'baseline') -eq 'motion') { $ui.Motion.IsChecked = $true }
    else { $ui.Basic.IsChecked = $true }
    & $refresh
    $ui.Grip.Add_Click({
        Show-GripEditor
    })
    $ui.Folder.Add_Click({
        Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ArgumentList ('"' + $PSScriptRoot + '"')
    })
    $ui.Game.Add_Click({
        $picker = [Microsoft.Win32.OpenFileDialog]::new()
        $picker.Title = 'Select the game executable'
        $picker.Filter = 'Application (*.exe)|*.exe'
        if ($picker.ShowDialog($window)) {
            if ($picker.FileName -match '\\(vodka|vodka-launcher|vodka-vr-restore)\.exe$') {
                $ui.Status.Text = 'Select the game executable instead of a launcher.'
                return
            }
            [IO.File]::WriteAllText($gameFile, $picker.FileName, $utf8)
            $ui.Status.Text = 'Game location updated.'
        }
    })
    $ui.Play.Add_Click({
        try {
            $null = Get-GameFile
            if (Get-Process -Name vodka -ErrorAction SilentlyContinue) { throw 'Close the running VODKA session before starting VRodka.' }
            $window.DialogResult = $true
        } catch { $ui.Status.Text = $_.Exception.Message }
    })
    if ($SelfTest) {
        Show-GripEditor -Verify
        $ui.Motion.IsChecked = $true
        if (!$ui.Experiments.IsEnabled -or !$ui.Engine.SelectedItem) { throw 'Launcher mode test failed.' }
        $ui.Basic.IsChecked = $true
        if ($ui.Experiments.IsEnabled) { throw 'Baseline must disable Motion options.' }
        $window.Measure([Windows.Size]::new(560,662))
        $window.Arrange([Windows.Rect]::new(0,0,560,662))
        $window.UpdateLayout()
        $window.Close()
        Write-Host 'Launcher mode, layout and upscaler checks passed. No session started.'
        exit 0
    }
    if ($window.ShowDialog() -ne $true) { exit 0 }
    $engine = $ui.Engine.SelectedItem
    $stereo = [int][bool]$ui.Geometry.IsChecked
    $mode = if ($ui.Motion.IsChecked) { 'motion' } else { 'baseline' }
    Save-Options $ini @{mode=$mode}
    Save-Options $vr @{
        launcher_geometry=$stereo
        launcher_upscaler=$engine
        touch=[int][bool]$ui.Contact.IsChecked
        world_contact=[int][bool]$ui.Contact.IsChecked
    }
}
$game = Get-GameFile
if (Get-Process -Name vodka -ErrorAction SilentlyContinue) { throw 'Another VODKA session is active.' }
$env:LARP_DLSS_PATH = "$PSScriptRoot\dlss"
$env:LARP_FSR_PATH = "$PSScriptRoot\fsr"
$env:LARP_XESS_PATH = "$PSScriptRoot\xess"
$env:LARP_SHADER_REPLACE = $null
$env:LARP_MNK_BINDINGS = "$PSScriptRoot\bindings.ini"
$env:LARP_LOG = 'info'
$env:LARP_ASYNC_COMPUTE = '0'
$env:LARP_FRAME_GENERATION = 'off'
$env:LARP_XESS_FG = '0'
$env:LARP_MFG_UNLOCKER = $null
$env:LARP_NO_MODS = '1'
$env:LARP_UPSCALER = $engine.ToLowerInvariant()
$env:LARP_UPSCALER_SCALE = '0.6666666666666666'
$env:LARP_RESOLUTION = '1920x1080'
$env:LARP_VR = '1'
$env:LARP_VR_GEOMETRY = "$stereo"
$env:LARP_FRAME_RATE = '60'
$env:LARP_DISPLAY_MODE = 'borderless'
if ($Check) {
    & $exe run $game --console series-x
    exit $LASTEXITCODE
}
Write-Host 'Starting VRodka. Press End to recenter. Press Ctrl+End to return to Baseline.'
# Run without a shell so paths with spaces or punctuation stay one argument.
$job = Start-Process -FilePath $exe -WorkingDirectory $PSScriptRoot -NoNewWindow -Wait -PassThru -ArgumentList ('run "' + $game + '" --execute --console series-x -- -skipToIIS') -RedirectStandardOutput "$PSScriptRoot\vr-output.log" -RedirectStandardError "$PSScriptRoot\vr-game.log"
if ($job.ExitCode -ne 0) { Write-Host "VODKA stopped with code $($job.ExitCode). Check vr-game.log and vr-output.log." }
exit $job.ExitCode
