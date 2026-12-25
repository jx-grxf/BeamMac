# Testing the Steam start by hand

The scenarios in `Tests/Scripts/steam.sh` run against a fake Steam. These steps need a real account, about 15 minutes and a BeamNG that is installed. Keep a terminal next to it with

```sh
while true; do bin/steam status; sleep 2; done
```

| # | Do | Expect |
|---|---|---|
| 1 | `bin/stop`, then `bin/beamng` | `starting`, `ready`, `launching`, `running`. No launcher window with a choice of renderers. |
| 2 | Drive a little, quit the game, `bin/stop` | "Closing Steam", maybe "saving to the cloud", then "Stopped". Not "Steam does not answer". |
| 3 | `bin/beamng` again | No "cloud conflict" dialog. In `logs/cloud_log.txt` no new line "incomplete sync after previous run". |
| 4 | In Steam's own window click Play | The game starts directly, without BeamNG's launcher. |
| 5 | `bin/beamng --launcher` | Steam restarts once and BeamNG's launcher opens. |
| 6 | Sign out in Steam, `bin/beamng`, wait three minutes before signing in | State `login` the whole time, Steam is not restarted, the game starts after the login. |
| 7 | In the app: sign out in Steam, click Drive | The login window comes to the front by itself. Quitting BeamMac ends Steam within a minute. |
| 8 | `bin/stop`, turn Wi-Fi off, `bin/beamng` | Either the game in offline mode or a message that names the reason. Never two Steams in Activity Monitor. |
| 9 | Drive on another PC, then `bin/beamng` with unsynced changes here | State `question`; Steam's dialog comes to the front in the app; BeamMac does not choose. |

## DirectX 12

Nobody has played this way with BeamMac yet, so look at the picture and not only at the states. Pick DirectX 12 under Settings → Advanced, or use the terminal.

| # | Do | Expect |
|---|---|---|
| 10 | `bin/stop`, then `bin/beamng --dx12` for the first time | "Downloading DirectX 12 support", about 100 MB, then Steam and the game. In the app the percentage moves. |
| 11 | In the main menu open `beamng.log` in BeamNG's user folder | "Attempting to create GFX" names Direct3D 12, and there is no line with `0x80070057` or "command signature". |
| 12 | Load West Coast USA, drive five minutes, change the car, look into the mirrors | No missing or flickering objects, no black surfaces. Write down what is wrong, with a screenshot. |
| 13 | Options → Graphics in the game | FSR as the upscaler, sharp menus. |
| 14 | Quit, then `bin/beamng --dx12` again | No download. |
| 15 | Start, then end BeamNG in Activity Monitor before the main menu | The app says that it closed right away and offers "Start with DirectX 11". That starts Steam once more and the game with DXMT. |
| 16 | `bin/beamng` | DirectX 11 looks as before. Steam's own Play button uses it, too. |
| 17 | The controller with DirectX 11 and 12 | Works in both. |

## Notes

Not every conflict comes from BeamMac: the first start after the update may still show one, because the last session of the old version was cut off.

If a step fails, note the time and keep `data/logs/steam.log`. Steam's own logs contain account data, so do not attach them to an issue.
