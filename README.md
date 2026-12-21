# VRodka

OpenXR support for **VODKA 0.8.1** on Windows x64. Start seated with headset tracking and a gamepad, then switch to tracked controllers, adjustable grips and two-handed aiming from the same launcher.

[**Download Preview 1 for Windows**](https://github.com/theonetwoone/VRodka/releases/download/v0.1.0-preview.1/VRodka-0.1.0-preview.1-win64.zip) · [Installation and controls](GUIDE.md) · [Release notes and checksum](https://github.com/theonetwoone/VRodka/releases/tag/v0.1.0-preview.1)

<img src="docs/launcher.png" alt="VRodka launcher with Motion and its two optional experiments selected" width="445">

## Start here

1. Confirm that the game already works in VODKA 0.8.1. Connect the headset to your PC and select your OpenXR runtime.
2. Download **VRodka-0.1.0-preview.1-win64.zip** above. Use **Extract All** and open **Install.cmd** in the extracted folder.
3. Pick **vodka.exe** in your working VODKA folder. In the second dialog, pick the **game executable** you normally open with VODKA.
4. Open the **VRodka** shortcut. Leave **Baseline** selected, choose a supported upscaler and click **Start VR**.
5. Press **End** while facing forward. Once you can move around in first person, use **F10 → Controls → VR controls → Motion**. **Ctrl+End** returns to Baseline.

The installer creates a separate copy. It verifies the packaged files and selected runtime libraries, and leaves the original installation alone. VRodka supplies its own modified executable. It shares the usual game saves and may share VODKA settings and caches. It does not include the game.

## What to try

| Mode or option | What it does |
| --- | --- |
| Baseline | Head tracking with gamepad controls. The gameplay view uses one source camera. |
| Motion | Controller-driven arms and hands, grip and trigger finger poses, a game-aim indicator and support-hand blending. |
| Geometric stereo and seated lean | Alternates the game camera between measured eye positions. Falls back to a single viewpoint when frames cannot be paired reliably. |
| Hand contact with visible surfaces | Reconstructs small surfaces from depth and limits hand motion against them. Contact is local to the tracked hands. |
| Edit grips | Adjust the two controllers independently and fine-tune supported weapon attachments. |

**Preview status.** Start with both experiments off. Tracking and clothing can vary by animation. Alternating eyes can produce judder. The red dot shows the game camera's aim direction. Shots can land elsewhere. Surface contact cannot move objects or reliably detect geometry behind other objects. Finger poses use controller inputs.

Automated tests cover synthetic poses, attachment reads, controls and software-rendered stereo frames. Live headset behavior, performance and GPU-specific compatibility remain unverified for this preview. [See the guide](GUIDE.md) for known limits and recovery steps.

## Source and credits

The [source patch](source/VRodka.patch) applies to the pinned VODKA revision. The [build script](tools/Build.ps1) fetches that revision into a new directory, applies the patch, updates a generated options header and builds both executables. The [installer source](installer) includes the launcher and its default settings. See [credits and build instructions](CREDITS.md) and [GPL-3.0](LICENSE).

VRodka is an independent community modification. Thanks to the [VODKA contributors](https://github.com/skuza-oss/vodka) and [egaliTechnology/larp-vr](https://github.com/egaliTechnology/larp-vr).
