# Troubleshooting

The same answers in German: [johannesgrof.me/de/projects/beammac](https://johannesgrof.me/de/projects/beammac/#problems).

## BeamMac asks for Rosetta

Wine, Steam and the game are Intel programs and need Rosetta 2. BeamMac offers to install it. The update to macOS 27 removes Rosetta, so BeamMac asks again afterwards. By hand:

```sh
softwareupdate --install-rosetta --agree-to-license
```

Apple provides [full Rosetta only up to macOS 27](https://support.apple.com/en-us/102527). Whether BeamMac can run on macOS 28 is open.

## Not enough space

BeamMac needs about 70 GB. To use another disk, click **Change…** before you install. Later, **Settings → Storage → Move…** takes everything along.

## Steam hangs or the game does not start

- Steam needs about a minute after opening BeamMac until it is logged in. The status line shows what BeamMac waits for.
- Quit BeamMac, which also closes Steam, and open it again. Finish the login including Steam Guard, then click **Drive**.
- **Settings → Advanced → Repair** loads missing parts again. Your game, mods and saves stay.
- The log is in `~/Library/Application Support/BeamMac/data/logs/steam.log`.

## Steam keeps running after BeamMac is closed

Give it a minute: Steam closes by itself once your saves are in the cloud. Avoid **Force Quit**. If Steam is still there afterwards, open BeamMac again, which ends a stuck Steam, or run this in the Terminal:

```sh
/Applications/BeamMac.app/Contents/Resources/BeamMac/bin/stop --force
```

BeamMac 0.2.0 could leave Steam behind and fill the disk with `steam.log`. Update to 0.2.1, which cleans this up at its first start.

## Low frame rate or stutter

- Traffic costs the most. Turn it off or keep it at two or three cars.
- Turn mirrors off. They draw the scene a second time.
- Play in full screen or borderless. A window reacts a little later.
- Turn off Low Power Mode in System Settings.
- Choose a frame limit your Mac always holds.
- Stutter during the first minutes on a new map is the shader cache filling up. It is gone on the next visit.

## Flickering or missing objects

Take your mods out and test again. If DirectX 12 is on, go back to DirectX 11 under **Settings → Advanced**: 12 is a beta. Clearing the shader cache under **Settings → Storage** is safe.

## Throttle and steering feel late on the keyboard

BeamNG eases key presses on purpose: full throttle takes about a third of a second. Turn on **Settings → Driving → Quick keys**.

## The controller does nothing

Open the controller page in BeamMac. If the live test moves but the game does not react, quit the game, connect the controller and start again. Bindings are in the game under **Options → Controls**. Leave Steam Input off for BeamNG.drive.

## BeamMP does not connect

Start the game with the BeamMP button. The launcher has to run before the main menu loads, so quit the game first if it is open. Then open **More → Multiplayer** in the game. BeamMP calls the Mac a [secondary platform](https://docs.beammp.com/game/getting-started/) where bugs are to be expected. The log is in `data/logs/beammp.log`.

## Graphics settings are gone after a restart

BeamMac writes its own values at every start. Change quality, mirrors, traffic and frame limit in BeamMac. Everything it does not list stays as you set it in the game.

## Remove everything

**Settings → Storage → Uninstall…** deletes the game, Steam and everything BeamMac installed, and offers a backup of your saves first. Then move BeamMac from Applications to the Trash.

## Report a bug

[Open an issue](https://github.com/jx-grxf/BeamMac/issues/new/choose) with your chip, memory, macOS version, BeamMac version and the report or log from the app. Logs can contain your user name, so look through them first. Without a GitHub account, write to contact@johannesgrof.me.
