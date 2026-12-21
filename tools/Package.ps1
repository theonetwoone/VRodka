#requires -Version 7.2
<#
.SYNOPSIS
Package VRodka Preview offline from a fresh build and the official VODKA 0.8.1 ZIP.
.PARAMETER BuildDir
Checkout produced by Build.ps1, containing target/release.
.PARAMETER UpstreamZip
Local copy of the official vodka-win64.zip for VODKA 0.8.1.
.PARAMETER OutputDir
New directory for the release ZIP and its .sha256 checksum.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$BuildDir,
    [Parameter(Mandatory)][string]$UpstreamZip,
    [Parameter(Mandatory)][string]$OutputDir
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$version = '0.1.0-preview.1'
$name = "VRodka-$version-win64.zip"
$expected = 'E12BD35AA927EF22825E6AE130B85F83DE66BAF06BF6E869C755F0D3662DE040'
$root = Split-Path -Parent $PSScriptRoot
$tree = (Get-Item -LiteralPath $BuildDir).FullName
$release = (Get-Item -LiteralPath (Join-Path $tree 'target/release')).FullName
$destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDir)
if (Test-Path -LiteralPath $destination) { throw 'OutputDir already exists. Choose a new directory.' }

function Get-Digest([byte[]]$Bytes) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes))
}

# Check UTF-8 paths, JSON escapes and wide strings in the exact bytes that
# will be shipped. Never rewrite a binary to remove a private path.
$homeDir = [Environment]::GetFolderPath('UserProfile')
if (!$homeDir) { throw 'Cannot determine user profile for privacy check.' }
# VODKA embeds its compile-time workspace to protect the source tree from
# runtime writes. Only the canonical, account-independent build path may ship.
$protectedDirs = @($homeDir)
if ($tree -ine "C:\VRodka-build-$version") { $protectedDirs += $tree }
$privatePaths = foreach ($dir in $protectedDirs) {
    foreach ($path in $dir, $dir.Replace('\','/'), $dir.Replace('\','\\')) {
        foreach ($encoding in [Text.Encoding]::UTF8, [Text.Encoding]::Unicode) {
            [Text.Encoding]::Latin1.GetString($encoding.GetBytes($path))
        }
    }
}
$manifest = [Collections.Generic.SortedDictionary[string,string]]::new([StringComparer]::Ordinal)
$names = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
function Add-ReleaseEntry([string]$Path, [byte[]]$Bytes) {
    if (!$names.Add($Path) -or !$Bytes.Length) { throw "Duplicate or empty entry '$Path'." }
    $raw = [Text.Encoding]::Latin1.GetString($Bytes)
    foreach ($needle in $privatePaths) {
        if ($raw.Contains($needle, [StringComparison]::OrdinalIgnoreCase)) {
            throw "Private path found in '$Path'. Check compiler path remapping and inputs."
        }
    }
    if ($Path -ceq 'payload/vodka.exe' -and !$raw.Contains("VODKA-BUILD-ID:da4549a-vrodka-$version;")) {
        throw 'Unexpected vodka.exe build ID. Rebuild with tools/Build.ps1.'
    }
    if ($Path.StartsWith('payload/')) { $manifest.Add($Path.Substring(8), (Get-Digest $Bytes)) }
    $entry = $archive.CreateEntry($Path, [IO.Compression.CompressionLevel]::Optimal)
    $entry.LastWriteTime = [DateTimeOffset]::new(2000, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
    $stream = $entry.Open()
    try { $stream.Write($Bytes, 0, $Bytes.Length) } finally { $stream.Dispose() }
}

function Add-ReleaseFile([string]$Path, [string]$Source) {
    $file = Get-Item -LiteralPath $Source -Force
    if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected a regular file for '$Path'."
    }
    Add-ReleaseEntry $Path ([IO.File]::ReadAllBytes($file.FullName))
}

function Add-UpstreamFiles {
    # Hash and read from the same open stream. Do not extract the upstream
    # launcher, runtime helpers or binaries, even into a temporary directory.
    $inputFile = [IO.File]::OpenRead((Get-Item -LiteralPath $UpstreamZip).FullName)
    try {
        if ((Get-FileHash -InputStream $inputFile -Algorithm SHA256).Hash -cne $expected) {
            throw 'Unexpected SHA-256 for the official VODKA 0.8.1 ZIP.'
        }
        $inputFile.Position = 0
        $zip = [IO.Compression.ZipArchive]::new($inputFile, [IO.Compression.ZipArchiveMode]::Read)
        try {
            foreach ($item in $zip.Entries) {
                $path = $item.FullName
                if ($path -cnotmatch '^(shader-replace|licenses)/' -or !$item.Name) { continue }
                if ($path -cnotmatch '^(shader-replace/[\w./-]+\.(dxil|interface|cbvs|srvs|tsrvs|tuavs|views)|licenses/[\w./-]+\.(txt|md))$' -or
                    $path -match '/(\.{0,2})/') { throw "Unexpected upstream entry '$path'." }
                $source = $item.Open()
                $data = [IO.MemoryStream]::new()
                try {
                    $source.CopyTo($data)
                    Add-ReleaseEntry "payload/$path" $data.ToArray()
                } finally {
                    $source.Dispose()
                    $data.Dispose()
                }
            }
        } finally { $zip.Dispose() }
    } finally { $inputFile.Dispose() }
}

# Assemble in memory. Publish only after every input and digest has been
# checked. No recursive copy from a checkout or active installation.
$buffer = [IO.MemoryStream]::new()
try {
    $archive = [IO.Compression.ZipArchive]::new($buffer, [IO.Compression.ZipArchiveMode]::Create, $true)
    try {
        foreach ($file in 'Install.cmd', 'Install.ps1') {
            Add-ReleaseFile $file "$root/installer/$file"
        }
        foreach ($file in 'README.md', 'source/VRodka.patch', 'tools/Build.ps1', 'docs/launcher.png', 'docs/grips.png') {
            Add-ReleaseFile $file "$root/$file"
        }
        foreach ($file in 'GUIDE.md', 'LICENSE', 'CREDITS.md') {
            Add-ReleaseFile $file "$root/$file"
            Add-ReleaseFile "payload/$file" "$root/$file"
        }
        foreach ($file in 'vodka.exe', 'vodka-vr-restore.exe') {
            Add-ReleaseFile "payload/$file" "$release/$file"
        }
        $defaults = "$root/installer/defaults"
        $required = @('motion.ini', 'vr.ini', 'Start VR.cmd', 'Start-VRodka.ps1')
        $optional = @('Start Stereo.cmd', 'Configure.cmd', 'bindings.ini')
        foreach ($file in $required + $optional) {
            if ($file -in $required -or (Test-Path -LiteralPath "$defaults/$file")) {
                Add-ReleaseFile "payload/$file" "$defaults/$file"
            }
        }
        Add-UpstreamFiles
        $lines = foreach ($file in $manifest.Keys) { "$($manifest[$file])  $file" }
        Add-ReleaseEntry 'SHA256SUMS.txt' ([Text.Encoding]::UTF8.GetBytes(($lines -join "`n") + "`n"))
    } finally { $archive.Dispose() }
    $bytes = $buffer.ToArray()
} finally { $buffer.Dispose() }

$digest = Get-Digest $bytes
$null = New-Item -ItemType Directory -Path $destination
$output = [IO.File]::Open("$destination/$name", [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
try { $output.Write($bytes, 0, $bytes.Length) } finally { $output.Dispose() }
Set-Content -LiteralPath "$destination/$name.sha256" -Value "$digest  $name" -Encoding ascii
Write-Host "Packaged $($manifest.Count) payload files. SHA-256 $digest  $name"
