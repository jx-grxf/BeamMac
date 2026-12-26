import Foundation

/// A download or install Steam runs for BeamNG. Steam may leave the counters in
/// the app manifest at zero for minutes, so what it has written counts first.
struct GameTransfer: Equatable {
  var downloaded: Int64
  var toDownload: Int64
  var staged: Int64
  var toStage: Int64
  var paused: Bool
  /// Bytes on disk in Steam's download folder, 0 when that says nothing.
  var written: Int64 = 0

  var measuresFiles: Bool { written > 0 && toStage > 0 }

  /// Steam downloads compressed chunks first and then writes the files; the
  /// second phase can take as long as the first on a large update.
  var isDownloading: Bool { downloaded < toDownload }

  var fraction: Double {
    // Steam still checks and moves the files once all of them are written.
    if measuresFiles { return min(0.99, Double(written) / Double(toStage)) }
    if isDownloading { return toDownload > 0 ? Double(downloaded) / Double(toDownload) : 0 }
    return toStage > 0 ? Double(staged) / Double(toStage) : 1
  }
}

enum SteamManifest {
  // EAppState bits from Steam's appmanifest.
  private static let updateRequired = 2
  private static let updateRunning = 256
  private static let updatePaused = 512
  private static let updateStarted = 1024

  static func transfer(at url: URL) -> GameTransfer? {
    guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
    let values = keyValues(text)
    let flags = Int(values["StateFlags"] ?? "") ?? 0
    guard flags & (updateRequired | updateRunning | updatePaused | updateStarted) != 0 else { return nil }
    var transfer = GameTransfer(
      downloaded: Int64(values["BytesDownloaded"] ?? "") ?? 0,
      toDownload: Int64(values["BytesToDownload"] ?? "") ?? 0,
      staged: Int64(values["BytesStaged"] ?? "") ?? 0,
      toStage: Int64(values["BytesToStage"] ?? "") ?? 0,
      paused: flags & updatePaused != 0)
    // UpdateRequired alone, before Steam has sized the update, carries no numbers yet.
    guard transfer.toDownload > 0 || transfer.toStage > 0 else { return nil }
    let folder = url.deletingLastPathComponent().appending(path: "downloading/284160")
    // Steam reserves every file at full size first. Only a disk with sparse
    // files, such as APFS, tells reserved from written.
    if (try? folder.resourceValues(forKeys: [.volumeSupportsSparseFilesKey]))?.volumeSupportsSparseFiles == true {
      transfer.written = folder.directorySize()
    }
    return transfer
  }

  /// Top-level `"key" "value"` pairs of a VDF file; nested blocks are not needed here.
  private static func keyValues(_ text: String) -> [String: String] {
    var result: [String: String] = [:]
    for line in text.split(separator: "\n") {
      let parts = line.split(separator: "\"", omittingEmptySubsequences: false)
      // \t"Key"\t\t"Value" splits into ["\t", "Key", "\t\t", "Value", ""].
      guard parts.count >= 5 else { continue }
      let key = String(parts[1])
      if result[key] == nil { result[key] = String(parts[3]) }
    }
    return result
  }
}

/// One look at Steam through `bin/steam status`, so the app and the scripts
/// always agree on what it is doing.
struct SteamStatus: Equatable, Sendable {
  var state: SteamState = .off
  /// Which step an update, a login or a launch is at, for the log.
  var phase = ""
  /// Share of a client update that is loaded, while the size is known.
  var updateFraction: Double?
  /// Set for `.question`: cloud-conflict, cloud-failed or other.
  var question: String?
  /// Processes that may own one of Steam's windows, BeamNG's launcher included.
  var windowOwners: [pid_t] = []
  var beammpRunning = false
  var gamePID: pid_t?
  /// The app brought a newer Wine or DXMT; `runSetup` installs it.
  var engineOutdated = false

  init() {}

  init?(message: ScriptMessage) {
    guard let state = message.state else { return nil }
    self.state = state
    let values = message.values
    phase = values["task"] ?? values["phase"] ?? ""
    if let done = Double(values["done"] ?? ""), let total = Double(values["total"] ?? ""), total > 0 {
      updateFraction = min(1, done / total)
    }
    question = values["question"]
    windowOwners = "\(values["windows"] ?? "") \(values["launcher"] ?? "")".split(separator: " ").compactMap { pid_t($0) }
    beammpRunning = values["beammp"] != nil
    gamePID = values["game"].flatMap { pid_t($0) }
    engineOutdated = values["engine"] == "outdated"
  }

  /// While the game runs nothing else changes, and asking costs CPU time that
  /// belongs to the game; its process is enough.
  static func read(home: BeamMacHome, last: SteamStatus) -> SteamStatus? {
    if last.state == .running, let pid = last.gamePID, kill(pid, 0) == 0 { return last }
    return read(home: home)
  }

  static func read(home: BeamMacHome) -> SteamStatus? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/bash")
    process.arguments = [home.script("steam").path, "status"]
    process.environment = ScriptRunner.environment(home: home.root)
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    guard (try? process.run()) != nil else { return nil }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(decoding: data, as: UTF8.self).split(separator: "\n")
      .compactMap { ScriptMessage(line: String($0)) }
      .compactMap(SteamStatus.init(message:)).last
  }
}
