# VRodka Preview 1

VRodka is an independent modification of [VODKA 0.8.1](https://github.com/skuza-oss/vodka/releases/tag/v0.8.1), built from [da4549a](https://github.com/skuza-oss/vodka/tree/da4549a766325faecbd58d7c0b830b1614d2b44b). The upstream authors retain their original credits. VRodka changes the OpenXR, input, camera, skeletal pose, rendering and settings paths and supplies a separate Windows launcher and installer.

The [larp-vr project](https://github.com/egaliTechnology/larp-vr/tree/33d036359392a5fdc4f9dd1c8d14e6d58a531b21) by egaliTechnology and contributors informed the design of the geometric viewport, the arm and wrist solve, held-item synchronization and aim feedback. VRodka uses its own viewport matching and private pose buffers.

The [GPL version 3](LICENSE) accompanies the source and release. The compiled replacement shaders and accompanying notices come from the pinned VODKA Windows archive. Runtime libraries are selected from the user's existing VODKA installation during setup. Their respective upstream notices and terms apply.

## Build from source

Use the repository at the Preview 1 tag. On Windows x64, install Git, PowerShell 7.2 or newer, the Rust MSVC toolchain requested by VODKA, Visual Studio C++ Build Tools, and a Windows SDK containing DXC. Keep the build directory separate from the game and your normal installation.

```powershell
pwsh -File .\tools\Build.ps1 -BuildDir C:\VRodka-build-0.1.0-preview.1
```

The build script verifies the upstream commit, applies `source/VRodka.patch` and updates the generated ultrawide options header. It compiles `vodka.exe` and `vodka-vr-restore.exe`. To use a local upstream clone and cached dependencies, supply `-Upstream` with that clone's path and `-Offline`.

Use an unused build directory. The packaging check allows the neutral build path above because the upstream runtime embeds its source directory for output-path checks. Do not distribute binaries with a personal build path.

## Test and package

From the patched checkout, the following commands run the focused CPU tests and a Direct3D software-renderer test. The additional local mesh-reader fixture needs a separate opt-in setup and user-provided files. No game files are distributed.

```powershell
cargo test --locked -p larp-gpu --lib vr -- --test-threads=1
cargo test --locked -p larp-hle --lib vr -- --test-threads=1
cargo test --locked -p larp --bin vodka first_person_fov
$env:VRODKA_TEST_WARP = '1'
cargo test --locked -p larp-gpu --lib d3d12_stereo_readback -- --ignored --nocapture
```

From the VRodka repository, use the official [VODKA 0.8.1 Windows ZIP](https://github.com/skuza-oss/vodka/releases/download/v0.8.1/vodka-win64.zip). Package.ps1 verifies its digest and takes only the replacement shaders and notices. Use a new output directory.

```powershell
pwsh -File .\tools\Package.ps1 -BuildDir C:\VRodka-build-0.1.0-preview.1 -UpstreamZip .\vodka-win64.zip -OutputDir .\out
```

This preview leaves the VODKA shader replacement table unchanged. A different executable may trigger startup preparation. Keep the existing caches. No performance or driver-compatibility result follows from the build or the software-renderer test.
