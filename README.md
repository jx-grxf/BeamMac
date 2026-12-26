<div align="center">

# BeamMac

Unofficial free Mac app that installs and starts BeamNG.drive® on Apple Silicon.

[![CI](https://github.com/jx-grxf/BeamMac/actions/workflows/ci.yml/badge.svg)](https://github.com/jx-grxf/BeamMac/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/jx-grxf/BeamMac?label=release)](https://github.com/jx-grxf/BeamMac/releases/latest)
![Platform](https://img.shields.io/badge/platform-macOS%2014%2B%20·%20Apple%20Silicon-111111)
![License](https://img.shields.io/badge/license-MIT-blue)

<img src="docs/images/beammac.png" alt="BeamMac on macOS: pick a look for BeamNG.drive, Smooth, Balanced or Beautiful, and click Drive" width="820">

[Download](https://github.com/jx-grxf/BeamMac/releases/latest) · [Website](https://johannesgrof.me/projects/beammac/) · [Deutsch](https://johannesgrof.me/de/projects/beammac/) · [Help](docs/troubleshooting.md) · [Report a bug](https://github.com/jx-grxf/BeamMac/issues/new/choose)

</div>

**Play BeamNG.drive on a Mac, without Windows, a virtual machine or a paid tool.** The game has no Mac version. BeamMac sets up Wine, the Metal graphics layers and Steam for Windows, then starts the game with your mods and controller. You need no knowledge of any of that: the app takes you from the download to the first drive, step by step. This repository and [johannesgrof.me/projects/beammac](https://johannesgrof.me/projects/beammac/) are the official places to get it.

## Quick start

1. Download the DMG from [Releases](https://github.com/jx-grxf/BeamMac/releases/latest) and drag BeamMac into Applications.
2. Open BeamMac. It is signed and checked by Apple.
3. Click **Set Up BeamNG.drive**. BeamMac loads about 265 MB.
4. Log in to Steam when it opens, then click **Download BeamNG.drive**.
5. Pick a look and click **Drive**.

## Requirements

| | |
|---|---|
| Mac | Apple Silicon, M1 or newer |
| macOS | 14 or newer. Apple provides [full Rosetta only up to macOS 27](https://support.apple.com/en-us/102527), and BeamMac needs it |
| Memory | 16 GB, [BeamNG's own minimum](https://documentation.beamng.com/support/troubleshooting/requirements) |
| Free space | About 70 GB, 55 GB of it for the game |
| Game | Your own copy of BeamNG.drive on Steam |

## What it does

**Setup**

- Checks the Mac, then installs everything in three steps. Every download has a fixed version and checksum, most have a second address, and a broken download resumes.
- Keeps everything in `~/Library/Application Support/BeamMac` or on another disk. Your existing `~/.wine` stays untouched.

**Driving**

- Starts Steam hidden when BeamMac opens, so the game is up in about 25 seconds.
- Three looks (Smooth, Balanced, Beautiful) set quality, effects, traffic and frame limit together. Every value can be changed on its own.
- **Online** starts the official [BeamMP](https://beammp.com) launcher first, for multiplayer servers.
- When something fails, the window says why and offers the fix, for example the way back from DirectX 12 to DirectX 11. **Copy Report** leaves out your name and Steam account.

**Controllers and mods**

- PlayStation and Xbox controllers arrive in the game as standard gamepads. BeamMac shows the battery and has a live input test.
- Mod ZIPs go in by drag and drop and can be turned off without deleting them.

**Everything else**

- A small window for driving and a full one with mods and controllers.
- English and German, light and dark.
- Looks for new versions when it opens and installs them with one click. A beta channel is there for the curious.
- Back up saves, move the game to another disk, go back to the previous Wine or DXMT, remove everything.

**Limits**

- The game runs with DirectX 11. DirectX 12 is a beta you can switch on under **Settings → Advanced**: little tested, the game can crash, and it needs macOS 15. Vulkan is not available.
- Traffic costs the most frames, because every AI car computes its full physics on the processor.
- Steering wheels and VR are untested.

The website has [player reports per chip](https://johannesgrof.me/projects/beammac/#performance) and a [comparison with other ways to play](https://johannesgrof.me/projects/beammac/#compare).

## Help

| Problem | |
|---|---|
| Steam hangs or the game does not start | [Steam and game start](docs/troubleshooting.md#steam-hangs-or-the-game-does-not-start) |
| Low frame rate or stutter | [Performance](docs/troubleshooting.md#low-frame-rate-or-stutter) |
| Controller does nothing | [Controllers](docs/troubleshooting.md#the-controller-does-nothing) |
| BeamMP does not connect | [BeamMP](docs/troubleshooting.md#beammp-does-not-connect) |

Nothing fits? [Report a bug](https://github.com/jx-grxf/BeamMac/issues/new/choose), in English or German. BeamNG does not support compatibility layers, so please send problems with BeamMac here and not to BeamNG.

## Under the hood

BeamNG.drive and Steam run as Windows programs in Wine. The scripts in `bin/` and `lib/` do the work, the SwiftUI app runs them and reads their output. Details, licenses of all parts and the Terminal commands are in [docs/how-it-works.md](docs/how-it-works.md).

[Contributing and translating](CONTRIBUTING.md) · [Changelog](CHANGELOG.md) · [Security](SECURITY.md)

## License

MIT for BeamMac's own code, see [LICENSE](LICENSE). The parts it downloads keep their own licenses.

BeamMac is an unofficial project and not affiliated with BeamNG GmbH, Valve or Apple. BeamNG.drive® is a trademark of BeamNG GmbH.
