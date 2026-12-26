import Foundation
import Testing
@testable import BeamMac

@MainActor
struct ScriptRunnerTests {
  private static let repository = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

  /// Runs a script that has lib/messages.sh loaded.
  private func run(_ body: String, on runner: ScriptRunner) async throws -> Bool {
    let folder = FileManager.default.temporaryDirectory.appending(path: "BeamMacTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let script = folder.appending(path: "script")
    let messages = Self.repository.appending(path: "lib/messages.sh").path
    try "source '\(messages)'\n\(body)\n".write(to: script, atomically: true, encoding: .utf8)
    return await runner.run("Test", script: script, home: folder)
  }

  @Test func errorCarriesIdAndValues() async throws {
    let runner = ScriptRunner()
    let ok = try await run(
      "die download.not-found 'gone' 'weg' file=Template.tar.xz host=github.com status=404", on: runner)
    #expect(!ok)
    #expect(runner.failure?.error == .downloadNotFound)
    #expect(runner.failure?.values == ["file": "Template.tar.xz", "host": "github.com", "status": "404"])
    #expect(runner.lastFailure == "gone" || runner.lastFailure == "weg")
    #expect(!runner.lines.contains { $0.contains(ScriptMessage.tag) })
  }

  @Test func silentExitStillNamesAFailure() async throws {
    let runner = ScriptRunner()
    #expect(try await !run("exit 7", on: runner))
    #expect(runner.failure?.error == .scriptExit)
    #expect(runner.failure?.values["code"] == "7")
  }

  /// The error is printed right before the exit, after a lot of other output.
  @Test func lastLineIsNotLost() async throws {
    for _ in 0..<20 {
      let runner = ScriptRunner()
      _ = try await run("seq 1 3000; die setup.prefix-failed a b", on: runner)
      #expect(runner.failure?.error == .setupPrefixFailed)
    }
  }

  /// Wine leaves services running that inherit the pipe.
  @Test(.timeLimit(.minutes(1))) func backgroundProcessDoesNotBlock() async throws {
    let runner = ScriptRunner()
    let start = Date.now
    #expect(try await run("sleep 20 & disown; echo done", on: runner))
    #expect(-start.timeIntervalSinceNow < 10)
    #expect(runner.lines.last == "done")
  }

  @Test func nextRunClearsTheFailure() async throws {
    let runner = ScriptRunner()
    _ = try await run("exit 1", on: runner)
    #expect(try await run("true", on: runner))
    #expect(runner.failure == nil)
    #expect(runner.lastFailure == nil)
  }

  @Test func progressMovesWhileCurlRedrawsItsBar() async throws {
    let runner = ScriptRunner()
    let gate = FileManager.default.temporaryDirectory.appending(path: "BeamMacTests-gate-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: gate) }
    let body = """
      step graphics 2 6 a b
      printf '\\r###   12.5%%\\r######   42.0%%'
      while [[ ! -e '\(gate.path)' ]]; do sleep 0.05; done
      """
    async let finished = run(body, on: runner)
    let deadline = Date.now.addingTimeInterval(10)
    while runner.progress?.percent != 42, Date.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
    #expect(runner.progress?.percent == 42)
    #expect(runner.progress?.id == .graphics)
    #expect(runner.progress?.step == 2)
    #expect(runner.progress?.total == 6)
    try Data().write(to: gate)
    #expect(try await finished)
  }

  @Test(.timeLimit(.minutes(1))) func cancelEndsTheScriptWithoutAFailure() async throws {
    let runner = ScriptRunner()
    let root = FileManager.default.temporaryDirectory.appending(path: "BeamMacTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root.appending(path: "bin"), withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    // Holds the lock like bin/setup and waits for a child that never ends.
    let script = root.appending(path: "bin/setup")
    try "echo $$ >\"$BEAMMAC_HOME/setup.pid\"; echo up; tail -f /dev/null; echo late"
      .write(to: script, atomically: true, encoding: .utf8)
    async let finished = runner.run("Test", script: script, home: root)
    let deadline = Date.now.addingTimeInterval(10)
    while !runner.lines.contains("up"), Date.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
    runner.cancel(home: BeamMacHome(scripts: Self.repository, root: root))
    #expect(await !finished)
    #expect(runner.failure == nil)
    #expect(!runner.lines.contains("late"))
  }

  @Test func parsesMessageLines() {
    let message = ScriptMessage(line: "@beammac\tstatus\tsetup.unpack\ttext=Unpacking a=b\tpart=wine\tversion=10")
    #expect(message?.status == .setupUnpack)
    #expect(message?.text == "Unpacking a=b")
    #expect(message?.values == ["part": "wine", "version": "10"])
    #expect(ScriptMessage(line: "==> Unpacking") == nil)
  }

  /// Every id in the scripts has a case here and the other way round.
  @Test func idsMatchTheScripts() throws {
    var found: [String: Set<String>] = ["log": [], "step": [], "die": []]
    let call = try Regex(#"(?:^|[\s;(])(?:(log|die|announce) ([a-z0-9]+\.[a-z0-9.-]+)|(step) ([a-z0-9]+) [0-9]) "#)
    for folder in ["bin", "lib"] {
      let files = try FileManager.default.contentsOfDirectory(
        at: Self.repository.appending(path: folder), includingPropertiesForKeys: nil)
      for file in files {
        for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
          if line.drop(while: { $0 == " " }).hasPrefix("#") { continue }
          for match in line.matches(of: call) {
            let (kind, id) = match.output[1].substring.map { ($0, match.output[2].substring!) }
              ?? (match.output[3].substring!, match.output[4].substring!)
            found[kind == "announce" ? "log" : String(kind)]?.insert(String(id))
          }
        }
      }
    }
    #expect(found["log"] == Set(ScriptStatus.allCases.map(\.rawValue)))
    #expect(found["step"] == Set(ScriptStep.allCases.map(\.rawValue)))
    let own: Set<ScriptError> = [.scriptExit, .scriptStart, .settingsUnreadable]
    #expect(found["die"] == Set(ScriptError.allCases.filter { !own.contains($0) }.map(\.rawValue)))
  }
}
