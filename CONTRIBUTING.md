# Contributing

Bug reports, translations and small fixes help the most. For a larger change, open an issue first so we agree on the direction. English and German are both fine.

## Build

You need a Mac with Apple Silicon and Swift 6 (Xcode 16 or newer, or its command line tools). There is no Xcode project.

```sh
script/build_and_run.sh            # build dist/BeamMac.app and open it
script/build_and_run.sh install    # copy it to ~/Applications
script/build_and_run.sh release    # standalone bundle and dist/BeamMac-<version>.dmg
```

A development build runs the scripts of your checkout. Set `BEAMMAC_HOME` to a separate folder if you do not want to touch your own installation.

## Test

```sh
swift test                         # app
Tests/Scripts/download.sh          # downloads, against a local server
Tests/Scripts/steam.sh             # starting and stopping Steam, against a fake one
Tests/Scripts/dx12.sh              # the engine for DirectX 12
shellcheck -S warning bin/* lib/*.sh script/build_and_run.sh Tests/Scripts/*.sh
```

CI runs the same checks and builds the DMG. Changes to starting, Steam or graphics need a real start of the game; write in the pull request on which Mac and macOS version you tried it.

## Translate

Texts of the app are in `Resources/Localizable.xcstrings`, which Xcode opens as a table. Add your language with the plus button and fill in its column. Keep placeholders such as `%@` and `%lld`. The scripts report ids, and the app has a text for each of them, so you do not have to touch the scripts.

Test your language with `script/build_and_run.sh` and the language setting for BeamMac in System Settings. You can also open a translation issue and I add the file for you.

## Pull requests

- One topic per pull request, with screenshots for visible changes.
- Commit messages in English, starting with a verb: "Wait for the Steam login before handing over the game launch".
- Comments explain why something is done, not what the line does.
- New downloads need a fixed SHA-256 and an entry in [docs/how-it-works.md](docs/how-it-works.md) with source and license.
