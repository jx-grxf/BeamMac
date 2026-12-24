# Performance and latency: what is worth measuring

Checked in December 2026 against the documentation linked below. Nothing here is a measured gain; defaults change only after `bin/measure` shows one.

## How to compare

```sh
bin/measure run before --level west_coast_usa --seconds 60
bin/measure run after  --level west_coast_usa --seconds 60 <changed option>
bin/measure report before after
```

Leave the car where it spawns and record each setting three times, on power and in the same order again. The 1 % low says more about stutter than the average. The frame limit hides differences, so turn it off for GPU comparisons. Close Steam's window: its interface is drawn on the CPU.

## Candidates

| Setting | Today | What the documentation says | How to measure |
|---|---|---|---|
| DXMT version | 0.80-267 plus our frame latency patch | [0.81](https://github.com/3Shain/dxmt/releases/tag/v0.81) (8 Dec 2026) is 172 commits newer, with Direct3D 11 fixes and "improvements in performance and memory consumption". Our patch has to move along. | `run` with both builds, uncapped; look at the picture as well |
| BeamNG upscaler | `game`: DLSS at half resolution | BeamNG offers [no temporal upscaler with Direct3D 11](https://documentation.beamng.com/support/troubleshooting/direct3d12/), only FXAA, SMAA and SMAA T2x. The mode may just render fewer pixels. | `--upscaler game`, `metalfx`, `off`; compare GPU ms and screenshots |
| Frame limit on 60 Hz | 40 is offered everywhere | DXMT: the limit [must be a factor of the refresh rate](https://github.com/3Shain/dxmt/blob/main/docs/CUSTOMIZATION.md); 40 on 60 Hz can turn into 30. | `run` on a 60 Hz display, limit 40, look at the median |
| Frames in the queue | 2 instead of 3 | Our own DXMT option. Fewer frames wait, the CPU may wait more. | `run` with low latency on and off for the cost; Present Delay in the HUD for the gain |
| Display mode | Borderless | Game Mode [turns on when a game enters full screen](https://support.apple.com/en-us/105118), gives it priority and doubles the Bluetooth sampling rate. The HUD shows whether it is on. | HUD line "Game Mode" in both modes, then `run` |
| Frame limit with D3DMetal | BeamNG's own limiter | D3DMetal's Read Me documents `D3DM_MAX_FPS`. | `--d3dmetal`, median and stutters with each limiter |
| DirectX 12 | Beta on D3DMetal 4.0b4 | The Read Me: on macOS 27 its Metal 4 backend is on by default, `D3DM_MTL4=0` goes back to Metal 3. `D3DM_ENABLE_METALFX=1` turns DLSS into MetalFX. BeamNG says GPU-driven instancing saves CPU time in scenes with many objects. | `--dx12` against no option, same level and frame limit; then each variable |
| Wine 11 | 10.0_8 | Sikarugir publishes 11.0_2 (18 Dec 2026) without notes on performance. | Last; needs a full pass through `docs/testing-steam.md` |

## Fine as it is

- **MSync** is on with the Game Pack; `steam.log` confirms it with "msync: up and running". Its [author's figures](https://github.com/marzent/wine-msync) put it ahead of esync, on one machine and in another game.
- **AVX**: `ROSETTA_ADVERTISE_AVX` is off by default and works from macOS 15 (Read Me of D3DMetal). We set it; on macOS 14 it does nothing.
- **Low Power Mode**: the app already warns about it.
- **Retina**: only decides who scales. Covered by the upscaler comparison.

## Provable without the game

That MSync is up, which DXMT is loaded, the Steam start (time until `ready`), the CPU time Steam and BeamMac use while idle, and which frame limits divide the refresh rate. Frame rate, stutter, latency and Game Mode need the running game.

## Direct3D 11 is going away

BeamNG calls Direct3D 11 obsolete. After its removal it will ["remain available only through a separate Steam branch"](https://beamng.com/goto/post?id=1951304) with the last version that supports it; there is no date yet. DXMT's Direct3D 12 is still unreleased, so BeamMac will have to stay on that branch for a while:

1. As soon as the branch has a name, BeamMac enters it as `BetaKey` under `UserConfig` in `appmanifest_284160.acf` while Steam is closed, the same place Steam's own Betas page uses. Unverified until there is a branch to try it with.
2. New installs need it before the download, otherwise Steam loads the wrong 55 GB.
3. Mods and BeamMP follow the current version, so the app has to say that this one is frozen.
