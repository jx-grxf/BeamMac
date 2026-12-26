# BeamMac

Unofficial Mac app that installs and starts BeamNG.drive® on Apple Silicon. SwiftUI app plus Bash scripts, no Xcode project, macOS 14 and newer. How the parts work together: [docs/how-it-works.md](docs/how-it-works.md).

## Map

- `bin/`: the commands (`setup`, `beamng`, `beammp`, `steam`, `stop`, `wine`). `lib/`: what they share.
- `Sources/BeamMac/Model/`: state, settings and running the scripts. `Views/`: one file per page. `Design/`: theme and shared parts.
- `Resources/Localizable.xcstrings`: texts of the app; `script/sync_strings.sh` adds new ones. `config/`: default DXMT settings.
- `script/`: build, signing, notarizing, changelog. `docs/releases/`: release notes, read by the release workflow.
- `Tests/`: Swift tests and script tests.

## Commands

| Command | Purpose |
|---|---|
| `script/build_and_run.sh build` | Build `dist/BeamMac.app` without opening it |
| `swift test` | App tests |
| `Tests/Scripts/*.sh` | Script tests |
| `shellcheck -S warning bin/* lib/*.sh` | Lint, same as CI |
| `script/changelog.sh` | Write `CHANGELOG.md` again after adding release notes |

## Rules

- The scripts do the work, the app only starts them and reads their output. A feature has to work from the terminal too.
- Scripts run on the Bash 3.2 that ships with macOS.
- Every download gets a fixed SHA-256. D3DMetal is Apple's and is never uploaded or mirrored in this repository.
- `~/Library/Application Support/BeamMac` holds a 55 GB game and the player's saves. Never delete or rebuild the prefix without asking, and use a separate `BEAMMAC_HOME` for experiments.
- Never write BeamNG's `settings.json` when it cannot be read, and keep every value BeamMac does not manage.
- Visible texts exist in English and German. No text in the code that skips the string tables.
- Say "BeamNG.drive®" on first mention, "unofficial" where the app is introduced, and use no BeamNG logos or game pictures as our own.
- No made-up frame rates. Numbers name the Mac they were measured on.
- Comments explain the why. Commit messages are English sentences that start with a verb.

## Release

1. Write `docs/releases/v<version>.md` in the players' words, then run `script/changelog.sh`.
2. Raise the default version in `script/build_and_run.sh`.
3. Push the tag `v<version>`. The release workflow builds, signs when the secrets are set, and publishes the DMG and `appcast.xml`, the feed for the built-in updater. A tag like `v0.3.0-beta.1` makes a pre-release that only the beta channel gets.
4. Remove notes about the previous version from `README.md` and `docs/troubleshooting.md`. The website shows version notes from `src/data/beammac.ts` in the johannesgrof.me repository.
