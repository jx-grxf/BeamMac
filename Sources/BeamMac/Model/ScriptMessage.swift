import Foundation

/// A message from the scripts: a stable id plus values, so the app can phrase
/// it in its own words and language. Lines look like
/// `@beammac <kind> <id> text=… key=value …`, separated by tabs, and are written
/// by `emit` in lib/messages.sh.
struct ScriptMessage: Equatable, Sendable {
  enum Kind: String, Sendable { case step, status, error }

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
  var error: ScriptError? { kind == .error ? ScriptError(rawValue: id) : nil }
}

/// The steps of bin/setup, in order.
enum ScriptStep: String, CaseIterable, Sendable {
  case engine, graphics, assemble, prefix, configure, steam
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
  case steamRunning = "steam.running"
  case steamWaitingLogin = "steam.waiting-login"
  case steamRestartLogin = "steam.restart-login"
  case steamRestartHandoff = "steam.restart-handoff"
  case steamCheckingUpdates = "steam.checking-updates"
  /// backend
  case steamStarting = "steam.starting"
  /// path. Only for the log, never shown as the current status.
  case steamLog = "steam.log"
  case stopOrphans = "stop.orphans"
  case stopNothing = "stop.nothing"
  case stopDone = "stop.done"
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
  /// pid
  case setupAlreadyRunning = "setup.already-running"
  /// file
  case setupUnpackFailed = "setup.unpack-failed"
  case setupPrefixFailed = "setup.prefix-failed"
  case setupSteamFailed = "setup.steam-failed"
  /// Anything the script did not expect. step, command
  case setupStepFailed = "setup.step-failed"
  /// option
  case launchUnknownOption = "launch.unknown-option"
  /// upscaler
  case launchUnknownUpscaler = "launch.unknown-upscaler"
  case launchNotSetUp = "launch.not-set-up"
  /// backend
  case launchBackendMissing = "launch.backend-missing"
  case beammpUnreachable = "beammp.unreachable"
  /// version
  case beammpVersion = "beammp.version"
  /// version
  case beammpChecksum = "beammp.checksum"
  /// path
  case beammpNoPort = "beammp.no-port"
  /// The script ended without naming a reason. From ScriptRunner; script, code
  case scriptExit = "script.exit"
  /// The script could not be started at all. From ScriptRunner; script
  case scriptStart = "script.start"
}
