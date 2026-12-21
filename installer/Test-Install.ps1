#requires -Version 5.1
# Run with a local VODKA 0.8.1 folder. No game files or launch required.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$RuntimePath)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'VRodkaChecks-' + [Guid]::NewGuid().ToString('N'))
$package = "$root\Extracted [test] & package"
$payload = "$package\payload"
$runtime = "$root\VODKA test"
$game = "$root\Game folder\test-$([char]0x00F8).exe"
$play = "$root\Release [test]\Play"
$ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$encoding = [Text.UTF8Encoding]::new($false)
$manifest = "$package\SHA256SUMS.txt"

function Write-Example([string]$Path, [string]$Text) {
    $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path, $Text, $encoding)
}
function Invoke-Check([string]$Name, [int]$Expected, [string[]]$Arguments) {
    $result = & $ps -NoProfile -File "$package\Install.ps1" @Arguments
    if ($LASTEXITCODE -ne $Expected) { throw "$Name failed. $result" }
    Write-Host "Passed $Name"
}

try {
    $manifestLines = foreach ($name in @(
        'vodka.exe', 'vodka-vr-restore.exe', 'Start VR.cmd', 'Start Stereo.cmd', 'Configure.cmd',
        'Start-VRodka.ps1', 'motion.ini', 'vr.ini', 'shader-replace\nvidia-od\test.dxil', 'LICENSE'
    )) {
        $path = "$payload\$name"
        Write-Example $path 'dummy payload'
        (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash + '  ' + $name.Replace('\', '/')
    }
    [IO.File]::WriteAllLines($manifest, [string[]]$manifestLines, $encoding)
    foreach ($name in 'Install.ps1', 'Install.cmd') {
        [IO.File]::Copy("$PSScriptRoot\$name", "$package\$name")
    }
    foreach ($name in 'SDL3.dll', 'D3D12\D3D12Core.dll', 'fsr\amd_fidelityfx_loader_dx12.dll', 'fsr\amd_fidelityfx_upscaler_dx12.dll') {
        $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$runtime\$name"))
        [IO.File]::Copy("$RuntimePath\$name", "$runtime\$name")
    }
    foreach ($name in 'vodka.exe', 'bindings.ini', 'vr.ini', 'fsr\addon.dll', 'private.txt') {
        Write-Example "$runtime\$name" 'private source data'
    }
    $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($game))
    $pe = [byte[]]::new(256)
    $pe[0] = 77; $pe[1] = 90; $pe[60] = 128
    $pe[128] = 80; $pe[129] = 69; $pe[132] = 100; $pe[133] = 134
    $pe[152] = 11; $pe[153] = 2
    [IO.File]::WriteAllBytes($game, $pe)

    $options = @('-RuntimePath', $runtime, '-GamePath', $game, '-Destination', $play, '-NoShortcut')
    $result = & "$package\Install.cmd" -VerifyOnly
    if ($LASTEXITCODE -ne 0) { throw "CMD verification failed. $result" }
    Write-Host 'Passed CMD verification'
    Invoke-Check 'all runtime files' 0 @('-RuntimePath', $RuntimePath, '-VerifyOnly')
    Invoke-Check 'explicit inputs' 0 ($options + '-VerifyOnly')
    if ([IO.Directory]::Exists($play)) { throw 'VerifyOnly created the destination.' }
    $result = & "$package\Install.cmd" @options
    if ($LASTEXITCODE -ne 0) { throw "CMD fresh copy failed. $result" }
    Write-Host 'Passed fresh copy via CMD'
    if ([IO.File]::ReadAllText("$play\game-path.txt", $encoding).TrimEnd() -cne $game) {
        throw 'Game path did not round-trip.'
    }
    if ([IO.File]::ReadAllText("$play\vr.ini") -ne 'dummy payload') { throw 'Settings leaked.' }
    foreach ($name in 'bindings.ini','private.txt','fsr\addon.dll',[IO.Path]::GetFileName($game)) {
        if ([IO.File]::Exists("$play\$name")) { throw "Unexpected copy of $name." }
    }
    Write-Example "$play\motion.ini" 'edited by user'
    Invoke-Check 'idempotent repeat' 0 $options
    if ([IO.File]::ReadAllText("$play\motion.ini") -ne 'edited by user') { throw 'Settings overwritten.' }
    Write-Example "$play\vodka.exe" 'different release'
    Invoke-Check 'refuse different release' 1 $options
    if ([IO.File]::ReadAllText("$play\vodka.exe") -ne 'different release') { throw 'Build overwritten.' }

    $empty = "$root\New Play"
    $options = @('-RuntimePath', $runtime, '-GamePath', $game, '-Destination', $empty, '-NoShortcut')
    $junction = "$payload\link"
    try {
        $null = New-Item -ItemType Junction -Path $junction -Target $runtime
        Invoke-Check 'payload junction' 1 $options
    } finally { if ([IO.Directory]::Exists($junction)) { [IO.Directory]::Delete($junction) } }
    $junction = "$root\linked"
    try {
        $null = New-Item -ItemType Junction -Path $junction -Target $runtime
        Invoke-Check 'destination junction' 1 @('-RuntimePath', $runtime, '-GamePath', $game, '-Destination', "$junction\test")
        Invoke-Check 'runtime junction' 1 @('-RuntimePath', $junction, '-VerifyOnly')
    } finally { if ([IO.Directory]::Exists($junction)) { [IO.Directory]::Delete($junction) } }
    Write-Example "$root\bad.exe" 'not executable'
    Invoke-Check 'invalid game header' 1 @('-VerifyOnly', '-GamePath', "$root\bad.exe")
    Invoke-Check 'refuse VODKA as game' 1 @('-VerifyOnly', '-GamePath', "$runtime\vodka.exe")
    Invoke-Check 'missing runtime folder' 1 @('-VerifyOnly', '-RuntimePath', "$root\absent")
    Invoke-Check 'refuse install in runtime' 1 @('-RuntimePath', $runtime, '-GamePath', $game, '-Destination', "$runtime\Play")
    [IO.File]::Delete("$runtime\fsr\amd_fidelityfx_upscaler_dx12.dll")
    Invoke-Check 'incomplete upscaler' 1 $options
    Write-Example "$runtime\SDL3.dll" 'different runtime'
    Invoke-Check 'bad runtime pin' 1 $options
    Write-Example "$payload\rogue.dll" 'unexpected'
    Invoke-Check 'unlisted file' 1 @('-VerifyOnly')
    [IO.File]::Delete("$payload\rogue.dll")
    foreach ($name in '..\parent.txt', 'C:\root.txt', 'names.txt:other', 'CON.txt', 'shader-replace\sub.\bad.dxil', 'vodka.EXE') {
        [IO.File]::WriteAllLines($manifest, [string[]]($manifestLines + (('0'*64) + '  ' + $name)), $encoding)
        Invoke-Check "reject $name" 1 @('-VerifyOnly')
    }
    [IO.File]::WriteAllLines($manifest, [string[]]$manifestLines, $encoding)
    Write-Example "$payload\vodka.exe" 'corrupted payload'
    Invoke-Check 'bad payload hash' 1 @('-VerifyOnly')
    if ([IO.Directory]::Exists($empty)) { throw 'Failed validation wrote files.' }
} finally {
    $target = [IO.Path]::GetFullPath($root)
    if ([IO.Path]::GetDirectoryName($target) -eq [IO.Path]::GetTempPath().TrimEnd('\') -and
        [IO.Path]::GetFileName($target) -match '^VRodkaChecks-[0-9a-f]{32}$' -and [IO.Directory]::Exists($target)) {
        [IO.Directory]::Delete($target, $true)
    }
}
