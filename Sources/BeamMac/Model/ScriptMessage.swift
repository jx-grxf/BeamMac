import Foundation

/// A message from the scripts: a stable id plus values, so the app can phrase
/// it in its own words and language. Lines look like
/// `@beammac <kind> <id> text=… key=value …`, separated by tabs, and are written
/// by `emit` in lib/messages.sh.
struct ScriptMessage: Equatable, Sendable {
  enum Kind: String, Sendable { case step, status, error, state }

  var kind: Kind
  var id: String
  /// The script's own wording, in the language of BEAMMAC_LANG. Good enough to
  /// show when the app has no text for the id.
  var text: String
  var values: [String: String] = [:]

  static let tag = "@beammac"

  init(kind: Kind, id: String, text: String, values: [String: String] = [:]) {
    self.kind = kind
    self.id = id
    self.text = text
    self.values = values
  }

  init?(line: String) {
    let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
    guard fields.count >= 3, fields[0] == Self.tag, let kind = Kind(rawValue: String(fields[1])) else { return nil }
    var values: [String: String] = [:]
    for field in fields.dropFirst(3) {
      guard let equals = field.firstIndex(of: "=") else { continue }
      values[String(field[..<equals])] = String(field[field.index(after: equals)...])
    }
    let text = values.removeValue(forKey: "text") ?? ""
    self.init(kind: kind, id: String(fields[2]), text: text, values: values)
  }

  var step: ScriptStep? { kind == .step ? ScriptStep(rawValue: id) : nil }
  var status: ScriptStatus? { kind == .status ? ScriptStatus(rawValue: id) : nil }
  var state: SteamState? { kind == .state ? SteamState(rawValue: id) : nil }
  var error: ScriptError? { kind == .error ? ScriptError(rawValue: id) : nil }
}

/// The steps of bin/setup, in order, and the download before the first start
/// with DirectX 12.
enum ScriptStep: String, CaseIterable, Sendable {
  case engine, graphics, assemble, prefix, configure, steam
  case dx12
}

/// What Steam is doing, from `bin/steam status`; explained in lib/steam.sh.
enum SteamState: String, CaseIterable, Sendable {
  case off
  /// done and total in KB while it downloads
  case updating
  case starting
  /// Needs the user: the login window is open.
  case login
  case ready
  /// task
  case launching
  /// Needs the user: Steam shows a dialog. question, as in `steam.question`
  case question
  /// BeamNG's own launcher window is open.
  case launcher
  case running
  case stopping
  /// No progress for too long; the next start repairs it. was, phase, age
  case stuck

  /// Steam shows a window the user has to deal with.
  var needsUser: Bool { self == .login || self == .question || self == .launcher }
}

/// What a script is doing. The comments name the values that come along.
enum ScriptStatus: String, CaseIterable, Sendable {
  /// file, host
  case downloadStart = "download.start"
  /// file, host
  case downloadResume = "download.resume"
  /// part (wine, template, libraries, dxmt), version
  case setupUnpack = "setup.unpack"
  /// backend (d3dmetal, wined3d)
  case setupBuildVariant = "setup.build-variant"
  /// The setup goes on; only the D3DMetal backend is missing afterwards.
  case setupD3DMetalUnavailable = "setup.d3dmetal-unavailable"
  case setupSteamPresent = "setup.steam-present"
  case setupSteamInstall = "setup.steam-install"
  case setupDone = "setup.done"
  /// phase (check, download, install, restart), percent (empty unless it downloads)
  case steamUpdating = "steam.updating"
  /// Steam came back from its own update.
  case steamRelaunch = "steam.relaunch"
  case steamWaitingLogin = "steam.waiting-login"
  /// The login window is open; the start goes on by itself afterwards.
  case steamLogin = "steam.login"
  /// question (cloud-conflict, cloud-failed, other). Only the user may answer:
  /// for a conflict the choice decides which saves survive.
  case steamQuestion = "steam.question"
  /// Steam hung and is restarted, once per start. phase
  case steamRepair = "steam.repair"
  case steamRestartSettings = "steam.restart-settings"
  case steamCheckingUpdates = "steam.checking-updates"
  /// Only from `bin/steam tidy`.
  case steamLogEmptied = "steam.log-emptied"
  /// backend
  case steamStarting = "steam.starting"
  case launchAsking = "launch.asking"
  /// task, Steam's own name for the step
  case launchPreparing = "launch.preparing"
  /// Steam updates BeamNG and starts it afterwards.
  case launchUpdatingGame = "launch.updating-game"
  /// BeamNG's own window with the renderer choice, see `--launcher`.
  case launchLauncher = "launch.launcher"
  case launchRunning = "launch.running"
  case launchAlreadyRunning = "launch.already-running"
  case stopGame = "stop.game"
  case stopSteam = "stop.steam"
  /// Steam still uploads the saves; ending it now causes a cloud conflict.
  case stopCloud = "stop.cloud"
  case stopForced = "stop.forced"
  case stopOrphans = "stop.orphans"
  case stopNothing = "stop.nothing"
  case stopDone = "stop.done"
  case cancelDone = "cancel.done"
  /// seconds
  case measureRecording = "measure.recording"
  case uninstallRemoving = "uninstall.removing"
  case uninstallDone = "uninstall.done"
  case beammpOffline = "beammp.offline"
  /// version
  case beammpInstalled = "beammp.installed"
  case beammpRunning = "beammp.running"
  case beammpStarting = "beammp.starting"
}

/// Why a script gave up. Running it again is safe after every one of these; a
/// setup continues where it stopped.
enum ScriptError: String, CaseIterable, Sendable {
  /// The server no longer has the file. file, host, status
  case downloadNotFound = "download.not-found"
  /// file, host, status
  case downloadHTTP = "download.http"
  /// file, host
  case downloadConnection = "download.connection"
  /// The half stays on disk and the next run continues it. file, host
  case downloadInterrupted = "download.interrupted"
  /// file, host
  case downloadChecksum = "download.checksum"
  /// Disk full or no permission. file, path
  case downloadWrite = "download.write"
  case setupUnsupportedMac = "setup.unsupported-mac"
  case setupRosettaMissing = "setup.rosetta-missing"
  /// path
  case setupNotWritable = "setup.not-writable"
  /// free, required (both in GB)
  case setupDiskSpace = "setup.disk-space"
  case setupGameRunning = "setup.game-running"
  /// pid
  case setupAlreadyRunning = "setup.already-running"
  /// file
  case setupUnpackFailed = "setup.unpack-failed"
  case setupPrefixFailed = "setup.prefix-failed"
  case setupSteamFailed = "setup.steam-failed"
  /// Anything the script did not expect. step, command
  case setupStepFailed = "setup.step-failed"
  /// Hung again after the automatic restart. phase
  case steamStuck = "steam.stuck"
  /// Steam quit by itself while starting, twice.
  case steamClosed = "steam.closed"
  case steamLoginTimeout = "steam.login-timeout"
  /// pid
  case launchAlreadyStarting = "launch.already-starting"
  /// The question is still open in Steam. question
  case launchUnanswered = "launch.unanswered"
  /// The user closed Steam's dialog.
  case launchCancelled = "launch.cancelled"
  case launchFailed = "launch.failed"
  case launchNoGame = "launch.no-game"
  /// BeamNG ended right after its start.
  case launchGameExited = "launch.game-exited"
  /// option
  case launchUnknownOption = "launch.unknown-option"
  /// upscaler
  case launchUnknownUpscaler = "launch.unknown-upscaler"
  case launchNotSetUp = "launch.not-set-up"
  /// backend
  case launchBackendMissing = "launch.backend-missing"
  /// required
  case launchDX12MacOS = "launch.dx12-macos"
  case beammpUnreachable = "beammp.unreachable"
  /// version
  case beammpVersion = "beammp.version"
  /// version
  case beammpChecksum = "beammp.checksum"
  /// path
  case beammpNoPort = "beammp.no-port"
  case measureGameRunning = "measure.game-running"
  case measureNothing = "measure.nothing"
  /// Nothing was removed. path
  case uninstallNotOurs = "uninstall.not-ours"
  /// path
  case uninstallFailed = "uninstall.failed"
  /// BeamNG's settings.json does not parse. From AppModel; path.
  /// `resetGameSettings` puts it aside.
  case settingsUnreadable = "settings.unreadable"
  /// The script ended without naming a reason. From ScriptRunner; script, code
  case scriptExit = "script.exit"
  /// The script could not be started at all. From ScriptRunner; script
  case scriptStart = "script.start"
}
