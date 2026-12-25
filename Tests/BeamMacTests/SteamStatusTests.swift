import Foundation
import Testing
@testable import BeamMac

struct SteamStatusTests {
  @Test func readsTheStateLine() throws {
    let message = try #require(ScriptMessage(
      line: "@beammac\tstate\tquestion\ttext=Steam has a question\tphase=booted\twindows=12 34\tquestion=cloud-conflict\tlauncher=56"))
    let status = try #require(SteamStatus(message: message))
    #expect(status.state == .question)
    #expect(status.state.needsUser)
    #expect(status.question == "cloud-conflict")
    #expect(status.windowOwners == [12, 34, 56])
  }

  @Test func updateFraction() throws {
    let message = try #require(ScriptMessage(line: "@beammac\tstate\tupdating\ttext=x\tphase=download\tdone=50\ttotal=200"))
    #expect(SteamStatus(message: message)?.updateFraction == 0.25)
  }

  /// report_state in lib/steam.sh knows every state and no other.
  @Test func statesMatchTheScript() throws {
    let script = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().appending(path: "lib/steam.sh")
    let text = try String(contentsOf: script, encoding: .utf8)
    let states = text.matches(of: /\n    ([a-z]+)\) text=/).map { String($0.output.1) }
    #expect(Set(states) == Set(SteamState.allCases.map(\.rawValue)))
  }

  /// Steam leaves the counters at zero while it already writes an update.
  @Test func progressCountsTheWrittenFiles() throws {
    let folder = try TestFolder()
    let manifest = try folder.write(
      """
      "AppState"
      {
      \t"StateFlags"\t\t"1030"
      \t"BytesToDownload"\t\t"500000"
      \t"BytesDownloaded"\t\t"0"
      \t"BytesToStage"\t\t"4000000"
      \t"BytesStaged"\t\t"0"
      }
      """, to: "steamapps/appmanifest_284160.acf")
    #expect(SteamManifest.transfer(at: manifest)?.fraction == 0)

    let file = try folder.write(String(repeating: "x", count: 1_000_000), to: "steamapps/downloading/284160/a.zip")
    let handle = try FileHandle(forWritingTo: file)
    try handle.truncate(atOffset: 4_000_000)
    try handle.close()
    let fraction = try #require(SteamManifest.transfer(at: manifest)?.fraction)
    #expect(fraction > 0.2 && fraction < 0.35)
  }

  private func makeHome() throws -> BeamMacHome {
    let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
      .appending(path: "BeamMacTests-\(UUID().uuidString)/Prüfung", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return BeamMacHome(scripts: root, root: root)
  }

  private func remove(_ home: BeamMacHome) {
    try? FileManager.default.removeItem(at: home.root.deletingLastPathComponent())
  }

  @Test func findsTheGameInAnotherLibrary() throws {
    let home = try makeHome()
    defer { remove(home) }
    let fm = FileManager.default
    let library = home.root.appending(path: "Extern/SteamLibrary")
    try fm.createDirectory(at: library.appending(path: "steamapps"), withIntermediateDirectories: true)
    try Data().write(to: library.appending(path: "steamapps/appmanifest_284160.acf"))
    try fm.createDirectory(at: home.steamDirectory.appending(path: "steamapps"), withIntermediateDirectories: true)
    try fm.createDirectory(at: home.prefix.appending(path: "dosdevices"), withIntermediateDirectories: true)
    try fm.createSymbolicLink(at: home.prefix.appending(path: "dosdevices/z:"), withDestinationURL: URL(filePath: "/"))
    let windows = "Z:" + library.path.replacingOccurrences(of: "/", with: #"\\"#)
    let list = """
      "libraryfolders"
      {
      \t"0"
      \t{
      \t\t"path"\t\t"C:\\\\Program Files (x86)\\\\Steam"
      \t}
      \t"1"
      \t{
      \t\t"path"\t\t"\(windows)"
      \t}
      }
      """
    try list.write(to: home.steamDirectory.appending(path: "steamapps/libraryfolders.vdf"), atomically: true, encoding: .utf8)
    #expect(home.appManifest.path.hasSuffix("Extern/SteamLibrary/steamapps/appmanifest_284160.acf"))
    #expect(fm.fileExists(atPath: home.appManifest.path))
  }

  @Test func fallsBackToSteamsOwnLibrary() throws {
    let home = try makeHome()
    defer { remove(home) }
    #expect(home.gameDirectory.path.hasPrefix(home.steamDirectory.path))
  }

  @Test func missingDisk() {
    let scripts = URL(filePath: "/")
    #expect(BeamMacHome(scripts: scripts, root: URL(filePath: "/Volumes/No such disk/BeamMac")).diskMissing)
    #expect(!BeamMacHome(scripts: scripts, root: URL(filePath: "/Users/Shared/BeamMac")).diskMissing)
  }

  @Test func aChosenFolderGetsItsOwnSubfolder() throws {
    let home = try makeHome()
    defer { remove(home) }
    #expect(BeamMacHome.dataRoot(in: home.root).lastPathComponent == "BeamMac")
    try FileManager.default.createDirectory(at: home.root.appending(path: "engines"), withIntermediateDirectories: true)
    #expect(BeamMacHome.dataRoot(in: home.root) == home.root)
  }
}
