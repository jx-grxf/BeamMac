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

Not every conflict comes from BeamMac: the first start after the update may still show one, because the last session of the old version was cut off.

If a step fails, note the time and keep `data/logs/steam.log`. Steam's own logs contain account data, so do not attach them to an issue.
