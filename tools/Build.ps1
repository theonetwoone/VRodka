#requires -Version 7.2
<#
.SYNOPSIS
Build VRodka Preview for Windows x64 from the pinned VODKA 0.8.1 commit.
.DESCRIPTION
Requires Git, the upstream Rust toolchain, MSVC and the Windows SDK with DXC.
The checkout is retained so you can inspect the patch and rebuild locally.
.PARAMETER BuildDir
New directory for the patched checkout. Binaries go in target/release.
.PARAMETER Upstream
Optional local Git repository containing the pinned commit. Its working
tree and index are never copied. Otherwise fetch from the upstream remote.
.PARAMETER Offline
Require a local repository and run Cargo offline. The Rust toolchain and
all dependencies must already be installed or cached.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$BuildDir,
    [string]$Upstream,
    [switch]$Offline
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'Build on Windows with the x64 MSVC toolchain.' }
if ($env:GIT_DIR -or $env:GIT_COMMON_DIR -or $env:GIT_WORK_TREE -or $env:GIT_INDEX_FILE) {
    throw 'Run this script from a shell without Git repository overrides.'
}

$commit = 'da4549a766325faecbd58d7c0b830b1614d2b44b'
$patch = (Get-Item -LiteralPath "$PSScriptRoot/../source/VRodka.patch").FullName
$remote = 'https://github.com/skuza-oss/vodka.git'
if ($Upstream) {
    $remote = (Get-Item -LiteralPath $Upstream -Force).FullName
} elseif ($Offline) {
    throw 'Offline builds require -Upstream pointing to a local VODKA Git repository.'
}
$git = (Get-Command git.exe -CommandType Application | Select-Object -First 1).Source
$cargo = (Get-Command cargo.exe -CommandType Application | Select-Object -First 1).Source
$tree = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($BuildDir)
if (Test-Path -LiteralPath $tree) { throw 'BuildDir already exists. Choose a new directory.' }

function Invoke-BuildGit([string[]]$Arguments) {
    & $git -C $tree -c core.autocrlf=false @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Git $($Arguments[0]) failed ($LASTEXITCODE)." }
}

# Fetch a single commit into an independent repository. Never run checkout
# or apply in the caller's repository, even when using a local source.
$null = New-Item -ItemType Directory -Path $tree
Invoke-BuildGit @('init', '--quiet', '--template=')
Invoke-BuildGit @('fetch', '--no-tags', '--depth=1', $remote, $commit)
if ((Invoke-BuildGit @('rev-parse', '--verify', 'FETCH_HEAD^{commit}')) -cne $commit) {
    throw 'Unexpected upstream commit.'
}
Invoke-BuildGit @('checkout', '--quiet', '--detach', $commit)
Invoke-BuildGit @('apply', '--check', $patch)
Invoke-BuildGit @('apply', $patch)

# The upstream options writer emits a product name in a generated comment.
# Replace only that first line. Keep option values and credits intact.
$options = Join-Path $tree 'crates/larp-ultrawide/src/options.rs'
$source = [IO.File]::ReadAllText($options)
$header = [regex]'(?m)^const HEADER: &str = "// [^\r\n]+'
if ($header.Matches($source).Count -ne 1) { throw 'Unexpected options header.' }
$text = $header.Replace($source, 'const HEADER: &str = "// VRodka ultrawide options. Save changes before starting VODKA.')
[IO.File]::WriteAllText($options, $text, [Text.UTF8Encoding]::new($false))

# Encode flags separately so profile and checkout names can contain spaces.
# Use a child environment to leave all caller build settings unchanged.
$flags = foreach ($dir in @([Environment]::GetFolderPath('UserProfile'), $tree)) {
    if (!$dir) { throw 'Cannot determine path for compiler path remapping.' }
    "--remap-path-prefix=$dir=/build"
    "--remap-path-prefix=$($dir.Replace('\','/'))=/build"
}
$flags += '-Clink-arg=/PDBALTPATH:%_PDB%'
$process = [Diagnostics.ProcessStartInfo]::new($cargo)
$process.WorkingDirectory = $tree
$process.UseShellExecute = $false
$process.Environment['VODKA_BUILD_ID'] = 'da4549a-vrodka-0.1.0-preview.1'
$process.Environment['CARGO_PROFILE_RELEASE_LTO'] = 'off'
$process.Environment['CARGO_PROFILE_RELEASE_CODEGEN_UNITS'] = '16'
$process.Environment['CARGO_INCREMENTAL'] = '0'
$process.Environment['CARGO_TARGET_DIR'] = Join-Path $tree 'target'
$process.Environment['CARGO_ENCODED_RUSTFLAGS'] = $flags -join [char]31
$process.Arguments = 'build --locked --release -p larp -p larp-gpu --bin vodka --bin vodka-vr-restore'
if ($Offline) { $process.Arguments += ' --offline' }
$child = [Diagnostics.Process]::Start($process)
try {
    $child.WaitForExit()
    if ($child.ExitCode -ne 0) { throw "Cargo build failed ($($child.ExitCode))." }
} finally {
    $child.Dispose()
}
foreach ($name in 'vodka.exe', 'vodka-vr-restore.exe') {
    if (![IO.File]::Exists("$tree/target/release/$name")) { throw "Missing $name after build." }
}
Write-Host 'Build complete. Binaries are in target/release under BuildDir.'
