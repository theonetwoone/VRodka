#requires -Version 5.1
<#
.SYNOPSIS
Install VRodka Preview beside an existing VODKA 0.8.1 setup.
.PARAMETER VerifyOnly
Check the extracted package and any supplied inputs without writing files or showing dialogs.
.PARAMETER Destination
Exact new Play folder for an isolated test. Suppresses the Desktop shortcut.
#>
[CmdletBinding()]
param(
    [string]$RuntimePath,
    [string]$GamePath,
    [switch]$NoShortcut,
    [switch]$VerifyOnly,
    [string]$Destination
)
Set-StrictMode -Version 3
$ErrorActionPreference = 'Stop'
$version = '0.1.0-preview.1'
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$required = @('vodka.exe', 'vodka-vr-restore.exe', 'Start VR.cmd', 'Start-VRodka.ps1', 'motion.ini', 'vr.ini')
$optional = @('Start Stereo.cmd', 'Configure.cmd', 'bindings.ini')
# SHA-256 values from the VODKA 0.8.1 runtime installer. Never enumerate
# arbitrary DLLs, settings, add-ons or saves from the source installation.
$pins = [ordered]@{
    'SDL3.dll' = '66844F10251CC1C10619ED5D8E4E3224F564900EE6D69BA87D63DE782ADDAE40'
    'D3D12\D3D12Core.dll' = '70A6D47D335B4A15180544C01A35B84474522A369DC582D85FE057313A3AEAA0'
    'dlss\nvngx_dlss.dll' = 'D00B5B0AB29C3CA101B70C3A5ECB3A01B7EF33766A3383A28A18623083E6123E'
    'dlss\nvngx_dlssd.dll' = 'B49435AE346F227FEAFE7BBE937D88277EA0EE7323975EC06488F377FDB46CEE'
    'xess\libxess.dll' = '251659DD84A3E84DE67C886A4186E01F3ECA49B00641906FE38BB6B807E5D5B7'
    'xess\libxess_fg.dll' = 'EC5E0C65E075570C6EDE72618BB666D0BE0C2E10B2EA9762C0FE8CB8E375AB27'
    'xess\libxell.dll' = 'D2030DCD694FDA8F2EC7E044B13E6DB8F0B56D4BA9113A5EFAD334E3F3DED8C7'
    'fsr\amd_fidelityfx_loader_dx12.dll' = 'E2191D3C0828BE45EB8AFFD4E3EC0378F2293ADC345B772A7170EDCF3B021ECB'
    'fsr\amd_fidelityfx_upscaler_dx12.dll' = 'AAD4FCCCCB29084A655F9A4F9F613BD22C8C03FB4A0F8840148CC6543B4CCACE'
    'fsr\amd_fidelityfx_framegeneration_dx12.dll' = 'E6843252F58B0341A0D80F6A20BC0D840643EE95BC48C22CAC08745344577BB6'
}

function Assert-NameParts([string]$Name) {
    foreach ($part in $Name.Split('\')) {
        if (!$part -or $part -match '[\x00-\x1f<>:"/|?*]|[. ]$|^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)') {
            throw "Unsupported name in path '$Name'."
        }
    }
}

# Check every existing component before using its children. File.Exists and
# Test-Path alone can hide a dangling link or a permissions error.
function Get-PlainPath([string]$Path) {
    $path = $path.Replace('/', '\').TrimEnd('\')
    if ($path -notmatch '^[A-Za-z]:\\.' -or [IO.DriveInfo]::new($path.Substring(0, 3)).DriveType -eq 'Network') {
        throw 'Choose an absolute path on a local drive.'
    }
    Assert-NameParts $path.Substring(3)
    $full = [IO.Path]::GetFullPath($path)
    if ($full -ne $path) { throw "Ambiguous path '$path'." }
    $current = $path.Substring(0, 3)
    foreach ($part in $path.Substring(3).Split('\')) {
        $current = [IO.Path]::Combine($current, $part)
        try { $attr = [IO.File]::GetAttributes($current) }
        catch [IO.FileNotFoundException] { break }
        catch [IO.DirectoryNotFoundException] { break }
        if ($attr -band [IO.FileAttributes]::ReparsePoint) {
            throw "Choose a regular folder or file. A link or reparse point was found at '$current'."
        }
        if ($current -ne $full -and !($attr -band [IO.FileAttributes]::Directory)) {
            throw "Expected a folder at '$current'."
        }
    }
    return $full
}

function Assert-Checksum([string]$File, [string]$Expected) {
    $plain = Get-PlainPath $File
    $sha = [Security.Cryptography.SHA256]::Create()
    $stream = $null
    try {
        $stream = [IO.File]::OpenRead($plain)
        $actual = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', '')
        if ($actual -ne $Expected) { throw "SHA-256 mismatch for '$plain'." }
    } finally {
        if ($stream) { $stream.Dispose() }
        $sha.Dispose()
    }
}

function Read-Package([string]$Root) {
    $manifest = Get-PlainPath "$PSScriptRoot\SHA256SUMS.txt"
    $files = @{}
    $hasShader = $false
    foreach ($line in [IO.File]::ReadAllLines($manifest, $utf8)) {
        if ($line -notmatch '^([a-f0-9]{64})  (.+)$') { throw 'Malformed SHA256SUMS.txt.' }
        $hash = $Matches[1]
        $name = $Matches[2].Replace('/', '\')
        Assert-NameParts $name
        if ($files.ContainsKey($name)) { throw "Duplicate entry '$name'." }
        if ($name -match '^shader-replace\\.+\.(dxil|interface|cbvs|srvs|tsrvs|tuavs|views)$') {
            if ($name -match '\.dxil$') { $hasShader = $true }
        } elseif ($name -notin ($required + $optional) -and
                  $name -notmatch '^(licenses\\.+\.(txt|md)|[^\\]+\.(txt|md)|LICENSE(-[\w-]+)?)$') {
            throw "Unexpected package file '$name'."
        }
        if ($name -eq 'game-path.txt') { throw 'A package cannot supply the game path.' }
        $files[$name] = $hash
    }
    foreach ($name in $required) {
        if (!$files.ContainsKey($name)) { throw "Package is missing '$name'." }
    }
    if (!$hasShader) { throw 'Package is missing the compiled shaders.' }
    $dirs = [Collections.Generic.Stack[string]]::new()
    $dirs.Push($Root)
    while ($dirs.Count -gt 0) {
        foreach ($entry in [IO.Directory]::EnumerateFileSystemEntries($dirs.Pop())) {
            $plain = Get-PlainPath $entry
            if ([IO.Directory]::Exists($plain)) { $dirs.Push($plain); continue }
            $name = $plain.Substring($Root.Length + 1)
            if (!$files.ContainsKey($name)) { throw "Unlisted file in payload '$name'." }
        }
    }
    foreach ($name in $files.Keys) { Assert-Checksum "$Root\$name" $files[$name] }
    return $files
}

function Read-Runtime([string]$Root) {
    $marker = Get-PlainPath "$Root\vodka.exe"
    if (![IO.File]::Exists($marker)) { throw 'Select the VODKA 0.8.1 folder containing vodka.exe.' }
    $files = @{}
    foreach ($name in $pins.Keys) {
        $file = Get-PlainPath "$Root\$name"
        if (![IO.File]::Exists($file)) { continue }
        Assert-Checksum $file $pins[$name]
        $files[$name] = $pins[$name]
    }
    foreach ($name in 'SDL3.dll', 'D3D12\D3D12Core.dll') {
        if (!$files.ContainsKey($name)) { throw "Missing VODKA 0.8.1 runtime file '$name'." }
    }
    if (!$files.ContainsKey('xess\libxess.dll') -and !$files.ContainsKey('dlss\nvngx_dlss.dll') -and
        !($files.ContainsKey('fsr\amd_fidelityfx_loader_dx12.dll') -and $files.ContainsKey('fsr\amd_fidelityfx_upscaler_dx12.dll'))) {
        throw 'Select a VODKA 0.8.1 installation with at least one supported upscaler.'
    }
    return $files
}

function Assert-GameFile([string]$File) {
    if ([IO.Path]::GetExtension($File) -ne '.exe' -or
        [IO.Path]::GetFileName($File) -in @('vodka.exe', 'vodka-vr-restore.exe')) {
        throw 'Select the executable of the game.'
    }
    $reader = [IO.BinaryReader]::new([IO.File]::OpenRead($File))
    try {
        if ($reader.BaseStream.Length -lt 64 -or $reader.ReadUInt16() -ne 0x5a4d) {
            throw 'The selected file is not an executable.'
        }
        $reader.BaseStream.Position = 60
        $offset = $reader.ReadUInt32()
        if ($offset -lt 64 -or $offset -gt $reader.BaseStream.Length - 26) { throw 'Invalid executable header.' }
        $reader.BaseStream.Position = $offset
        if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne 0x8664) {
            throw 'Select the x64 executable of the game.'
        }
        $reader.BaseStream.Position = $offset + 24
        if ($reader.ReadUInt16() -ne 0x20b) { throw 'A 64-bit executable is required.' }
    } finally { $reader.Dispose() }
}

function Select-InputFile([string]$Title, [string]$Filter) {
    Add-Type -AssemblyName System.Windows.Forms
    $dialog = [Windows.Forms.OpenFileDialog]::new()
    try {
        $dialog.Title = $Title
        $dialog.Filter = $Filter
        $dialog.DereferenceLinks = $false
        $dialog.RestoreDirectory = $true
        if ($dialog.ShowDialog() -ne 'OK') { throw 'Setup cancelled.' }
        return $dialog.FileName
    } finally { $dialog.Dispose() }
}

function Confirm-Retry([string]$Message) {
    return [Windows.Forms.MessageBox]::Show($Message, 'VRodka Preview', 'RetryCancel', 'Warning') -eq 'Retry'
}

function Add-DesktopLink([string]$Play, [bool]$Ask) {
    if ($NoShortcut -or $Destination) { return }
    try {
        if ($Ask -and [Windows.Forms.MessageBox]::Show(
            'Create a VRodka Preview shortcut on your Desktop?', 'VRodka Preview', 'YesNo', 'Question') -ne 'Yes') {
            return
        }
        $desktop = [Environment]::GetFolderPath('DesktopDirectory')
        $file = Get-PlainPath "$desktop\VRodka $version.lnk"
        if ([IO.File]::Exists($file) -or [IO.Directory]::Exists($file)) {
            Write-Host 'An existing Desktop shortcut was left unchanged.'
            return
        }
        $shell = New-Object -ComObject WScript.Shell
        $link = $shell.CreateShortcut($file)
        $link.TargetPath = "$Play\Start VR.cmd"
        $link.WorkingDirectory = $Play
        $link.IconLocation = "$Play\vodka.exe,0"
        $link.Save()
        Write-Host 'Desktop shortcut created.'
    } catch { Write-Warning "Shortcut unavailable. You can open Start VR.cmd from '$Play'." }
}

function Copy-CheckedFiles([string]$Source, [hashtable]$Files, [string]$Stage) {
    foreach ($name in $Files.Keys) {
        $src = Get-PlainPath "$Source\$name"
        $dest = Get-PlainPath "$Stage\$name"
        $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
        [IO.File]::Copy($src, $dest, $false)
        Assert-Checksum $dest $Files[$name]
    }
}

# Clean only the files in our copy plan. Never follow a link or recursively
# delete a folder that another process might have put something into.
function Remove-PartialCopy([string]$Stage, [string[]]$Names) {
    try {
        $dirs = @{}
        foreach ($name in $Names) {
            $file = Get-PlainPath "$Stage\$name"
            if ([IO.File]::Exists($file)) { [IO.File]::Delete($file) }
            $dir = [IO.Path]::GetDirectoryName($file)
            while ($dir -and $dir.Length -gt $Stage.Length) {
                $dirs[$dir] = 1
                $dir = [IO.Path]::GetDirectoryName($dir)
            }
        }
        foreach ($dir in ($dirs.Keys | Sort-Object -Property Length -Descending)) {
            if ([IO.Directory]::Exists($dir)) { [IO.Directory]::Delete($dir, $false) }
        }
        [IO.Directory]::Delete($Stage, $false)
    } catch { Write-Warning "Partial setup files remain in '$Stage'." }
}

function Install-Preview {
    Write-Host "VRodka Preview $version"
    Write-Host 'Checking the extracted package...'
    $payload = Get-PlainPath "$PSScriptRoot\payload"
    $package = Read-Package $payload
    Write-Host "Verified $($package.Count) package files."
    $interactive = !$RuntimePath -or !$GamePath
    $play = if ($Destination) {
        Get-PlainPath $Destination
    } else {
        Get-PlainPath "$env:LOCALAPPDATA\VRodka\$version\Play"
    }
    if ($VerifyOnly) {
        if ($RuntimePath) { $null = Read-Runtime (Get-PlainPath $RuntimePath) }
        if ($GamePath) { Assert-GameFile (Get-PlainPath $GamePath) }
        Write-Host 'Verification complete. No files written.'
        return
    }

    if ([IO.Directory]::Exists($play) -or [IO.File]::Exists($play)) {
        Write-Host "Destination already exists. Preserving everything in '$play'."
        foreach ($name in $package.Keys) {
            $installed = Get-PlainPath "$play\$name"
            if (![IO.File]::Exists($installed)) { throw "Missing installed file '$name'. Use a fresh folder." }
            if ($name -notin @('motion.ini', 'vr.ini', 'bindings.ini')) {
                Assert-Checksum $installed $package[$name]
            }
        }
        $null = Read-Runtime $play
        if (![IO.File]::Exists((Get-PlainPath "$play\game-path.txt"))) { throw 'Missing game-path.txt.' }
        Write-Host 'This release is already installed. No files changed.'
        return
    }

    if ($RuntimePath) {
        $runtime = Get-PlainPath $RuntimePath
        $dlls = Read-Runtime $runtime
    } else {
        while ($true) {
            $choice = Select-InputFile 'Choose vodka.exe from a working VODKA 0.8.1 installation' 'VODKA|vodka.exe'
            try {
                $runtime = [IO.Path]::GetDirectoryName((Get-PlainPath $choice))
                $dlls = Read-Runtime $runtime
                break
            } catch { if (!(Confirm-Retry $_.Exception.Message)) { throw 'Setup cancelled.' } }
        }
    }
    Write-Host "Verified $($dlls.Count) VODKA runtime files."
    if ($GamePath) {
        $game = Get-PlainPath $GamePath
        Assert-GameFile $game
    } else {
        while ($true) {
            $choice = Select-InputFile 'Choose the executable of the game' 'Game executable|*.exe'
            try {
                $game = Get-PlainPath $choice
                Assert-GameFile $game
                break
            } catch { if (!(Confirm-Retry $_.Exception.Message)) { throw 'Setup cancelled.' } }
        }
    }
    foreach ($root in @($PSScriptRoot, $runtime, [IO.Path]::GetDirectoryName($game))) {
        if ($play.StartsWith("$root\", [StringComparison]::OrdinalIgnoreCase)) {
            throw 'Choose a destination outside the package, VODKA installation and game folder.'
        }
    }
    # Publish only a fully verified copy. Directory.Move refuses to replace
    # a competing install, even if it appeared after the initial check.
    $parent = [IO.Path]::GetDirectoryName($play)
    $stage = Get-PlainPath "$parent\.VRodka-$([Guid]::NewGuid().ToString('N'))"
    Write-Host "Installing to '$play'..."
    $null = [IO.Directory]::CreateDirectory($stage)
    try {
        Copy-CheckedFiles $payload $package $stage
        Copy-CheckedFiles $runtime $dlls $stage
        $config = Get-PlainPath "$stage\game-path.txt"
        $stream = [IO.File]::Open($config, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
        try {
            $bytes = $utf8.GetBytes($game + [Environment]::NewLine)
            $stream.Write($bytes, 0, $bytes.Length)
        } finally { $stream.Dispose() }
        [IO.Directory]::Move((Get-PlainPath $stage), (Get-PlainPath $play))
    } catch {
        Remove-PartialCopy $stage (@($package.Keys) + @($dlls.Keys) + 'game-path.txt')
        throw
    }
    Add-DesktopLink $play $interactive
    Write-Host "VRodka is ready. To play later, open '$play\Start VR.cmd'."
}

try { Install-Preview }
catch {
    [Console]::Error.WriteLine("VRodka setup stopped. $($_.Exception.Message)")
    exit 1
}
