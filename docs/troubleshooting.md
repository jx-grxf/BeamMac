# Troubleshooting

The same answers in German: [johannesgrof.me/de/projects/beammac](https://johannesgrof.me/de/projects/beammac/#problems).

## macOS does not open BeamMac

<!-- Drop this section with the first notarized release. -->
The build is not notarized yet, so macOS blocks the first start of every version. Close the message, open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to BeamMac.

## Setup stops without a message (0.1.1)

<!-- Drop this section once the fixed release is out. -->
Version 0.1.1 downloads a library package that has been replaced by a newer one at its source ([#2](https://github.com/jx-grxf/BeamMac/issues/2)). The progress bar disappears and nothing else happens.

1. Click **Installieren** once and wait until the bar disappears.
2. Paste this into Terminal. It loads the newer package from the same source, checks its SHA-256 and puts it where BeamMac expects it.
3. Click **Installieren** again.

```sh
cd ~/Library/Application\ Support/BeamMac && mkdir -p engines/tmp && cd engines/tmp &&
curl -fLO https://github.com/Sikarugir-App/Wrapper/releases/download/v1.0/Template-1.0.30.tar.xz &&
echo "addfb59e7eebf19a8a5cd119f968c73c6ab81ef0b3f6b47d4ebc74383e920eca  Template-1.0.30.tar.xz" | shasum -a 256 -c &&
tar xJf Template-1.0.30.tar.xz && cd Template-1.0.30.app/Contents &&
mv Frameworks ../../../frameworks && mv SharedSupport/renderer/dxmt ../../../dxmt &&
mv SharedSupport/renderer/d3dmetal ../../../d3dmetal && cd ../../.. && rm -rf tmp
```

## BeamMac asks for Rosetta

Wine, Steam and the game are Intel programs and need Rosetta 2. BeamMac offers to install it. The update to macOS 27 removes Rosetta, so BeamMac asks again afterwards. By hand:

```sh
softwareupdate --install-rosetta --agree-to-license
```

Apple provides [full Rosetta only up to macOS 27](https://support.apple.com/en-us/102527). Whether BeamMac can run on macOS 28 is open.

## Not enough space

BeamMac needs about 70 GB. To use another disk, change the storage location at the bottom of the maintenance page before you install. A later change does not move files that are already there.

## Steam hangs or the game does not start

- Steam needs about a minute after opening BeamMac until it is logged in. The status line shows what BeamMac waits for.
- Choose **Quit everything** on the maintenance page, open Steam from BeamMac, finish the login including Steam Guard, then click drive.
- Update Steam on the maintenance page. BeamMac only lets it look for updates once a week.
- The log is in `~/Library/Application Support/BeamMac/data/logs/steam.log`.

## Low frame rate or stutter

- Traffic costs the most. Turn it off or keep it at two or three cars.
- Turn mirrors off. They draw the scene a second time.
- Turn off Low Power Mode in System Settings.
- Choose a frame limit your Mac always holds.
- Stutter during the first minutes on a new map is the shader cache filling up. It is gone on the next visit.

## Flickering or missing objects

Take your mods out and test again. If it stays, switch the graphics backend from DXMT to D3DMetal in the advanced settings. Clearing the shader cache on the maintenance page is safe.

## The controller does nothing

Open the controller page in BeamMac. If the live test moves but the game does not react, quit the game, connect the controller and start again. Bindings are in the game under **Options → Controls**. Leave Steam Input off for BeamNG.drive.

## BeamMP does not connect

Start the game with the BeamMP button. The launcher has to run before the main menu loads, so quit the game first if it is open. Then open **More → Multiplayer** in the game. BeamMP calls the Mac a [secondary platform](https://docs.beammp.com/game/getting-started/) where bugs are to be expected. The log is in `data/logs/beammp.log`.

## Graphics settings are gone after a restart

BeamMac writes its own values at every start. Change quality, mirrors, traffic and frame limit in BeamMac. Everything it does not list stays as you set it in the game.

## Remove everything

Quit everything on the maintenance page. Delete BeamMac from Applications and the folder `~/Library/Application Support/BeamMac`. That folder also holds the game, your mods and your saves.

## Report a bug

[Open an issue](https://github.com/jx-grxf/BeamMac/issues/new/choose) with your chip, memory, macOS version, BeamMac version and the report or log from the app. Logs can contain your user name, so look through them first. Without a GitHub account, write to contact@johannesgrof.me.
