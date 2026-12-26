# How BeamMac works

BeamNG.drive and Steam run as Windows programs in a Wine prefix. The scripts in `bin/` and `lib/` do the work. The app runs them and reads their output, so the terminal and the app always behave the same.

## Parts

| Part | Source | License |
|---|---|---|
| Wine 10 engine | [Sikarugir](https://github.com/Sikarugir-App) | LGPL 2.1 |
| DXMT (Direct3D 11 to Metal) | [3Shain/dxmt](https://github.com/3Shain/dxmt), built with one patch from [jx-grxf/dxmt](https://github.com/jx-grxf/dxmt) | LGPL 2.1 |
| Libraries for Wine | packed by `script/pack_libraries.sh` from Sikarugir's builds, licence texts inside | see `licenses` in the archive |
| D3DMetal (Direct3D 12 to Metal, beta) | Apple, Game Porting Toolkit, inside [Sikarugir's template](https://github.com/Sikarugir-App/Wrapper) | Apple license, downloaded on your Mac, never redistributed here |
| BeamMP launcher | [BeamMP](https://github.com/BeamMP/BeamMP-Launcher), downloaded on demand | AGPL 3.0 |
| Steam for Windows | Valve | Steam Subscriber Agreement |

Each engine variant is an APFS clone, so DXMT, D3DMetal and plain WineD3D share one prefix and one Steam library at almost no extra space.

Setup knows a fixed version and SHA-256 for each part. What may be passed on also lies unchanged on `cdn.johannesgrof.me`, in case the original disappears.

## Starting the game

- Steam's own update check at startup hangs for 60 seconds under Wine. BeamMac skips it and lets Steam update once a week.
- Steam keeps running between drives. It only restarts when a setting needs a different environment.
- BeamMac tells the game which Direct3D to use, 11 unless you pick 12. Otherwise it would open its launcher or probe Direct3D 12 first.
- BeamMac writes its settings into the game's `settings.json` before each start. Values it does not manage stay as they are.
- The BeamMP launcher has to listen on port 4444 before the main menu loads, so it starts before the game. BeamMac checks its SHA-256 and looks for updates at most once a day.

## Graphics

- DXMT translates Direct3D 11 to Metal, scales with MetalFX and paces frames through Metal.
- DirectX 12 is a beta and runs on Apple's D3DMetal. BeamNG 0.40 needs version 4.0b4 or newer: 4.0b3 refuses its indirect draws with error 0x80070057, and objects are missing. Setup installs 4.0b3 with its libraries, so the first start with DirectX 12 downloads the newer D3DMetal (about 100 MB, Sikarugir template 1.0.31). The libraries stay the ones DirectX 11 was tested with. Apple asks for macOS 15.
- MetalFX and the shorter frame queue belong to DXMT. With DirectX 12 the game scales the picture with its own FSR, and its own limiter holds the frame rate.
- If a start with DirectX 12 fails, or the game closes within 45 seconds, BeamMac offers DirectX 11. **Use Recommended** goes back as well.
- The Game Pack is on by default: MSync for Wine's synchronization, AVX for Rosetta, no Steam overlay, and at most two frames queued ahead of the GPU instead of three. Turned off, the game starts the way plain Wine would.
- The balanced profile limits the game to 40 fps on 120 Hz displays, a third of the refresh rate, so every frame stays on screen for the same time. Displays with 60 Hz get 30 fps.
- As a window the game starts at 80 % of the display and then keeps the size you give it. The green button takes it to full screen. A small library, `lib/fullscreen.m`, is loaded into Wine for that; without it a strip as high as the title bar stays black.
- The resolution follows the display with the menu bar, and the MetalFX factor follows its backing scale.

## Controllers

Wine's default hands a PlayStation controller to the game as a raw HID device, which BeamNG never reads under Wine. BeamMac switches Wine to XInput gamepads through SDL and turns Steam Input off for BeamNG.drive, so Steam does not take the controller for itself.

## Terminal

```sh
bin/setup                          # engine, DXMT, D3DMetal, prefix, Steam
bin/beamng                         # start BeamNG with DXMT and MetalFX
bin/beamng --hud                   # with Apple's Metal HUD
bin/beamng --dx12                  # DirectX 12 on D3DMetal (beta)
bin/beamng --d3dmetal              # DirectX 11 on D3DMetal instead of DXMT, to compare
bin/beamng --upscaler off          # no MetalFX
bin/beamng --stock                 # without the Game Pack, as plain Wine would
bin/beamng --multiplayer           # start the BeamMP launcher first
bin/beammp install                 # fetch or update the BeamMP launcher
bin/beamng --steam-only            # open Steam
bin/stop                           # end Steam, BeamNG and the wineserver
bin/wine winecfg                   # any Wine command inside the prefix
```

`BEAMMAC_HOME` sets where engines, downloads and the prefix go. A checkout that already holds a prefix in `data/` keeps using it.
