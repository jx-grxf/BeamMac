import Foundation
import Observation

/// Where a script is, read from its step messages and curl's progress bar.
struct ScriptProgress: Equatable {
  var step: Int
  var total: Int
  /// Nil for a step this version of the app does not know.
  var id: ScriptStep?
  /// The script's own wording of the step.
  var title: String
  var percent: Double?

  var fraction: Double {
    let within = (percent ?? 0) / 100
    return min(1, (Double(step - 1) + within) / Double(max(total, 1)))
  }
}

@MainActor
@Observable
final class ScriptRunner {
  private(set) var lines: [String] = []
  private(set) var runningTitle: String?
  private(set) var progress: ScriptProgress?
  /// What the script is doing right now, e.g. `steam.waiting-login`.
  private(set) var statusMessage: ScriptMessage?
  /// Why the last script gave up; stays until the next one starts.
  private(set) var failure: ScriptMessage?
  /// A failure from outside the scripts, already phrased by the caller.
  private var reported: String?
  /// Set by `cancel`: the script then ends without a failure.
  private var cancelled = false
  /// Output after the last newline; pipes hand over arbitrary chunks.
  private var partialLine = Data()

  /// Fallback wording from the script, for views that do not look at the ids.
  var status: String? { statusMessage?.text.components(separatedBy: " (").first }
  var lastFailure: String? { reported ?? failure?.text }

  var isBusy: Bool { runningTitle != nil }

  private static let ansi = try! Regex(#"\u{1B}\[[0-9;]*m"#)
  private static let curlBar = try! Regex(#"^[#\s]*(\d{1,3}[.,]\d)%\s*$"#)
  private static let maxLines = 1500

  @discardableResult
  func run(_ title: String, script: URL, arguments: [String] = [], home: URL? = nil) async -> Bool {
    runningTitle = title
    failure = nil
    reported = nil
    progress = nil
    statusMessage = nil
    partialLine.removeAll()
    cancelled = false
    appendLine("$ \(script.lastPathComponent) \(arguments.joined(separator: " "))")

    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/bash")
    process.arguments = [script.path] + arguments
    process.currentDirectoryURL = script.deletingLastPathComponent().deletingLastPathComponent()
    process.environment = Self.environment(home: home)
    let output = ScriptOutput()
    process.standardOutput = output.pipe
    process.standardError = output.pipe
    output.onData = { [weak self] in
      Task { @MainActor in self?.append(output.take()) }
    }

    let status: Int32? = await withCheckedContinuation { continuation in
      process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
      do {
        try process.run()
      } catch {
        process.terminationHandler = nil
        continuation.resume(returning: nil)
      }
    }
    // The error is the last thing a script prints, so read what is left before
    // deciding how it ended.
    output.finish()
    append(output.take())
    flushPartialLine()

    runningTitle = nil
    progress = nil
    statusMessage = nil
    if cancelled {
      failure = nil
      return false
    }
    guard let status else {
      fail(.scriptStart, "\(script.lastPathComponent) could not be started.", ["script": script.lastPathComponent])
      return false
    }
    if status != 0 {
      if failure == nil {
        fail(
          .scriptExit, "\(script.lastPathComponent) ended unexpectedly (code \(status)).",
          ["script": script.lastPathComponent, "code": String(status)])
      }
      appendLine("Exit code \(status)")
    } else {
      // A script that recovered on its own did not fail.
      failure = nil
    }
    return status == 0
  }

  /// BEAMMAC_EVENTS adds the machine-readable lines, see lib/messages.sh.
  nonisolated static func environment(home: URL?) -> [String: String] {
    var environment = ProcessInfo.processInfo.environment
    if let home { environment["BEAMMAC_HOME"] = home.path }
    environment["BEAMMAC_EVENTS"] = "1"
    environment["BEAMMAC_LANG"] = Bundle.main.preferredLocalizations.first ?? "en"
    return environment
  }

  /// Ends the running script. Downloads stay on disk for the next try.
  func cancel(home: BeamMacHome) {
    guard isBusy else { return }
    cancelled = true
    launch(script: home.script("cancel"), home: home.root)
  }

  func fail(_ error: ScriptError, _ text: String, _ values: [String: String] = [:]) {
    failure = ScriptMessage(kind: .error, id: error.rawValue, text: text, values: values)
    reported = nil
    appendLine(text)
  }

  func clearFailure() {
    failure = nil
    reported = nil
  }

  func clear() { lines.removeAll() }

  func report(_ failure: String) {
    reported = failure
    appendLine(failure)
  }

  /// Starts a program that keeps running on its own, such as winecfg, without
  /// marking BeamMac as busy.
  func launch(script: URL, arguments: [String] = [], home: URL) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/bash")
    process.arguments = [script.path] + arguments
    process.environment = Self.environment(home: home)
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    do {
      try process.run()
    } catch {
      fail(.scriptStart, "\(script.lastPathComponent) could not be started.", ["script": script.lastPathComponent])
    }
  }

  #if DEBUG
    func setSample(progress: ScriptProgress?, status: ScriptMessage?, failure: ScriptMessage?) {
      (self.progress, statusMessage, self.failure) = (progress, status, failure)
    }
  #endif

  private func flushPartialLine() {
    let rest = partialLine
    partialLine.removeAll()
    read(line: rest)
  }

  /// Splits on the newline byte: a chunk may end inside a UTF-8 character, and
  /// Swift sees the "\r\n" of Wine programs as one character.
  private func append(_ data: Data) {
    guard !data.isEmpty else { return }
    partialLine.append(data)
    while let newline = partialLine.firstIndex(of: UInt8(ascii: "\n")) {
      let line = Data(partialLine[..<newline])
      partialLine = Data(partialLine[partialLine.index(after: newline)...])
      read(line: line)
    }
    // curl redraws its bar with carriage returns and ends the line only when
    // the download is done.
    if let bar = partialLine.lastIndex(of: UInt8(ascii: "\r")) {
      partialLine = Data(partialLine[bar...])
      readBar(String(decoding: partialLine, as: UTF8.self))
    }
  }

  private func read(line data: Data) {
    let line = String(decoding: data, as: UTF8.self).replacing(Self.ansi, with: "")
    // Keep only the last state of a redrawn line.
    let visible = line.split(whereSeparator: { $0 == "\r" || $0 == "\r\n" }).last.map(String.init) ?? ""
    if readBar(visible) { return }
    if let message = ScriptMessage(line: visible) {
      handle(message)
    } else if !visible.trimmingCharacters(in: .whitespaces).isEmpty {
      appendLine(visible)
    }
  }

  @discardableResult
  private func readBar(_ text: String) -> Bool {
    guard let bar = text.firstMatch(of: Self.curlBar) else { return false }
    progress?.percent = Double(String(bar.output[1].substring ?? "").replacingOccurrences(of: ",", with: "."))
    return true
  }

  private func handle(_ message: ScriptMessage) {
    switch message.kind {
    case .step:
      progress = ScriptProgress(
        step: Int(message.values["index"] ?? "") ?? 1,
        total: Int(message.values["total"] ?? "") ?? 1,
        id: message.step, title: message.text)
      statusMessage = nil
    case .status:
      progress?.percent = nil
      statusMessage = message
    case .error:
      failure = message
    case .state:
      // Only `bin/steam status` prints it, and SteamStatus reads that itself.
      break
    }
  }

  private func appendLine(_ line: String) {
    lines.append(line)
    if lines.count > Self.maxLines { lines.removeFirst(lines.count - Self.maxLines) }
  }
}

/// Collects a process's output off the main thread. Wine leaves services behind
/// that keep the pipe open, so waiting for its end would hang; `finish` takes
/// what is there and stops.
private final class ScriptOutput: @unchecked Sendable {
  let pipe = Pipe()
  var onData: (@Sendable () -> Void)? {
    didSet { startReading() }
  }

  private let lock = NSLock()
  private var buffer = Data()
  private var finished = false
  private let descriptor: Int32

  init() {
    descriptor = pipe.fileHandleForReading.fileDescriptor
    _ = fcntl(descriptor, F_SETFL, fcntl(descriptor, F_GETFL) | O_NONBLOCK)
  }

  private func startReading() {
    pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
      guard let self else { return }
      if !self.readAvailable() { handle.readabilityHandler = nil }
      self.onData?()
    }
  }

  func finish() {
    pipe.fileHandleForReading.readabilityHandler = nil
    _ = readAvailable()
    lock.withLock { finished = true }
  }

  func take() -> Data {
    lock.withLock {
      defer { buffer.removeAll() }
      return buffer
    }
  }

  /// False once the other end is closed.
  private func readAvailable() -> Bool {
    lock.withLock {
      guard !finished else { return false }
      var chunk = [UInt8](repeating: 0, count: 65_536)
      while true {
        let count = read(descriptor, &chunk, chunk.count)
        if count > 0 {
          buffer.append(contentsOf: chunk[..<count])
        } else if count == 0 {
          return false
        } else if errno != EINTR {
          return true
        }
      }
    }
  }
}
