# VRodka Preview 1 guide

## 1. Before installing

You need Windows x64, a working **VODKA 0.8.1** installation, your own compatible game files and a PC OpenXR runtime. For Motion, use two tracked controllers with grip and trigger inputs.

Open the normal VODKA installation first and confirm you can enter gameplay. Close VODKA before installing. Keep your normal shortcut. VRodka uses its own folder, but saves and some global settings and caches can be shared. Back up saves before testing and avoid overwriting a save that depends on other mods.

If your computer has been losing power unexpectedly, resolve that problem before playing. This preview has no hardware protection or stability guarantee.

## 2. Install

1. Open the [Preview 1 release](https://github.com/theonetwoone/VRodka/releases/tag/v0.1.0-preview.1). Under **Assets**, download **VRodka-0.1.0-preview.1-win64.zip**. The two automatic source archives are for developers.
2. Optionally compare the ZIP's SHA-256 with the published checksum. Open PowerShell in your download folder and run the command below.
3. Right-click the ZIP and use **Extract All**. Choose a short, local path outside the existing installation. Keep the extracted files together.
4. Double-click **Install.cmd** in the extracted folder. It opens Windows PowerShell. No administrator rights are needed.
5. In the first picker select **vodka.exe** from the working VODKA 0.8.1 folder. If you compiled VODKA, look in the build's **target → release** folder. It should contain **SDL3.dll**, **D3D12**, and at least one of **dlss**, **fsr** or **xess** with its runtime files.
6. In the second picker select the **game's .exe**. Use the same file you select when setting up VODKA.
7. Choose **Yes** for the optional Desktop shortcut. Setup finishes without launching the game.

```powershell
Get-FileHash .\VRodka-0.1.0-preview.1-win64.zip -Algorithm SHA256
```

The installer copies verified runtime libraries from the folder you selected. It stores the game path locally in `game-path.txt`. It does not copy the game, import third-party add-ons or replace the original VODKA executable. An existing installation of this preview is preserved.

**No shortcut?** Press **Win+R**, paste the path below and press Enter. Open **Start VR.cmd**.

```text
%LOCALAPPDATA%\VRodka\0.1.0-preview.1\Play
```

## 3. First session

1. Connect the headset to the PC. With Virtual Desktop, enter the PC session first and confirm that the headset and both controllers are awake. Choose the OpenXR runtime you normally use for PC VR.
2. Open **VRodka**. Select **Baseline**. Choose DLSS on a supported NVIDIA GPU, or an available compatible FSR or XeSS runtime. The list shows installed libraries. The graphics card must also support your choice.
3. Click **Start VR**. The preview requests 1920 × 1080, a 60 fps game target and frame generation off. The headset controls its own refresh rate.
4. Sit in your usual position, face forward and press **End**. Menus and loading screens may appear on a virtual screen. Wait until you can move around on foot in first person before judging tracking.
5. Open **F10 → Controls → VR controls**. Use left or right to choose **Motion**. Close the menu and raise one hand at a time. If you see gray test arms, turn **Motion arm overlay** off in the same menu.
6. For the next session choose Motion in the launcher. Try **one experimental option at a time**. Restart from the launcher to change stereo. Switch to Baseline with **Ctrl+End** if the image becomes uncomfortable.

## 4. Controls

| Action | Input |
| --- | --- |
| Recenter from your seated position | End |
| Open settings | F10 |
| Return to Baseline | Ctrl+End |
| Aim one-handed on foot | Squeeze the right grip firmly, leaving the left hand relaxed |
| Fire | Right trigger |
| Alternate aim input | Left trigger |
| Support with both hands | Hold both grips with the left controller ahead of the right and near the aiming line |
| Test wrist and sleeve alignment | Lift one hand, rotate it slowly and release the grip |

The pale pointer follows the controller when available. During active aiming the red dot follows the game's aim camera. Keep your right hand steady and turn your head slightly to compare them. Some animations or cameras keep control of the pose. A marker can disappear when no reliable aim sample exists.

**Geometric stereo and seated lean** alternates rendered eye positions, using your headset's measured eye separation. Lean is limited to 4.5 cm by default. Rapid turns, sideways movement or dropped frames can interrupt pairing or cause judder. The ordinary view remains available.

**Hand contact with visible surfaces** samples the depth image around each palm. Try a slow reach toward a broad, clearly visible wall. Small edges, transparent surfaces, fast gestures or parts of your own character can confuse the estimate. The hands may clip through surfaces. This feature doesn't apply physics forces to objects.

## 5. Align the grips

Open **Edit grips** in the launcher. The first two columns move the corresponding hand. The Weapon column adjusts recognized right-hand attachments while keeping the hand in place.

![VRodka grip alignment controls](https://raw.githubusercontent.com/theonetwoone/VRodka/v0.1.0-preview.1/docs/grips.png)

1. Leave the Weapon column at zero. Adjust one hand at a time. If the palm sits too low, try **5** in **Up (mm)**. Use **-5** to move it down.
2. Save grips and check again in first person. Change rotation in small steps of one or two degrees. Positive rotation follows the row label.
3. Once the hand looks right, adjust the Weapon column for grip alignment. One setting applies to all supported weapons. Unrecognized attachments can keep their original pose.
4. Use **Reset all → Save grips** to restore the neutral offsets. **Cancel** discards edits in the dialog.

Hand limits are ±60 mm and ±30 degrees. Weapon limits are ±40 mm and ±10 degrees. Settings are stored in `motion.ini`. Start the two-handed gesture with both controllers within 40 cm of each other. Keep the left hand forward. The effect tapers off as the distance approaches 10 cm or 55 cm.

## 6. Troubleshooting

| Symptom | First check |
| --- | --- |
| Setup says a file is missing | Extract the whole release ZIP again. Keep the payload and checksum file beside Install.cmd. |
| Windows blocks the script | Verify the download and review the scripts. If you trust the release and local policy permits, use the ZIP's Properties → Unblock option before extracting again. Leave managed security settings in place. |
| Runtime or checksum error | Use a working VODKA 0.8.1 folder with the matching runtime files. Repair it through VODKA first if needed. |
| Wrong executable or game moved | Select **Change game** in the launcher, then choose the game executable again. |
| No headset view | Connect to the PC first, check the active OpenXR runtime and restart VRodka. |
| Double image or discomfort | Return to Baseline. Close the game and disable geometric stereo before trying Motion again. |
| Hand sticks to scenery | Disable hand contact, recenter and check again. |
| Grip calibration looks wrong | Reset the grip editor and test one controller at a time with the gray arm overlay off. |
| Game fails to start | Close other VODKA sessions. Open the Play folder and check `vr-game.log` and `vr-output.log`. |
| Performance suddenly falls | Exit and check the local logs. The five-second frame samples include repeated source frames, skipped copies and available video memory information. |

**Check without playing.** In PowerShell, open the installed Play folder and run the following commands. The first checks launcher controls. The second asks VODKA to load and inspect the game image without starting gameplay.

```powershell
& '.\Start VR.cmd' -SelfTest
& '.\Start VR.cmd' -Check
```

Review logs locally. They can contain private paths. Remove personal data before sharing an excerpt.

## 7. Return to your usual setup

Exit VRodka and use your original VODKA shortcut. To uninstall, close both programs, remove only the VRodka shortcut and the versioned **0.1.0-preview.1** folder shown above. Keep any custom settings you want to reuse. Leave the game, other VODKA folders, saves and caches in place.

VRodka targets a specific VODKA revision. Updating VODKA alone does not update this copy. Install a matching VRodka release in its own folder when available.
