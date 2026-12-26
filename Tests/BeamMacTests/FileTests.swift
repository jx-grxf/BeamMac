import Foundation
import Testing
@testable import BeamMac

struct FileTests {
  private static let zipEnd = "PK\u{05}\u{06}" + String(repeating: "\0", count: 18)

  // MARK: Mods

  @Test func modsReadTheirStateFromTheGame() throws {
    let folder = try TestFolder()
    try folder.write(Self.zipEnd, to: "Coast.zip")
    try folder.write("cut off", to: "drift.zip")
    try folder.write(Self.zipEnd, to: "repo/police.zip")
    try folder.write(Self.zipEnd, to: "multiplayer/server.zip")
    try folder.write(#"{"header":{"version":1.1},"mods":{"coast":{"active":false}}}"#, to: "db.json")
    let mods = ModFolder(url: folder.url).read()
    #expect(mods.map(\.name) == ["Coast", "drift", "police"])
    #expect(mods.map(\.isOn) == [false, true, true])
    #expect(mods.map(\.isDamaged) == [false, true, false])
    #expect(mods.map(\.isFromGame) == [false, false, true])
  }

  @Test func turningModsOffKeepsTheRestOfTheDatabase() throws {
    let folder = try TestFolder()
    try folder.write(Self.zipEnd, to: "coast.zip")
    try folder.write(Self.zipEnd, to: "new.zip")
    try folder.write(#"{"header":{"version":1.1},"mods":{"coast":{"active":true,"stat":{"size":5}},"other":{"active":true}}}"#, to: "db.json")
    let library = ModFolder(url: folder.url)
    try library.setOn(false, library.read())
    #expect(library.read().allSatisfy { !$0.isOn })
    let data = try Data(contentsOf: folder.url.appending(path: "db.json"))
    let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let entries = try #require(root["mods"] as? [String: [String: Any]])
    #expect((entries["coast"]?["stat"] as? [String: Int])?["size"] == 5)
    #expect(entries["other"]?["active"] as? Bool == true)
    #expect(entries["new"]?["fullpath"] as? String == "/mods/new.zip")
  }

  @Test func damagedDatabaseIsNotOverwritten() throws {
    let folder = try TestFolder()
    try folder.write(Self.zipEnd, to: "coast.zip")
    try folder.write("{", to: "db.json")
    let library = ModFolder(url: folder.url)
    #expect(throws: (any Error).self) { try library.setOn(false, library.read()) }
    #expect(folder.read("db.json") == "{")
  }

  @Test func addingReplacesAnOlderVersion() throws {
    let folder = try TestFolder()
    let source = try folder.write("new", to: "downloads/coast.zip")
    try folder.write("old", to: "mods/coast.zip")
    let library = ModFolder(url: folder.url.appending(path: "mods"))
    try library.add(source)
    #expect(folder.read("mods/coast.zip") == "new")
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.appending(path: "mods").path) == ["coast.zip"])
  }

  // MARK: Backup

  @Test func backupBringsSavesBackWithoutMods() throws {
    let folder = try TestFolder()
    let user = folder.url.appending(path: "user")
    try folder.write("one", to: "user/settings/settings.json")
    try folder.write("car", to: "user/vehicles/etk/my.pc")
    try folder.write("mod", to: "user/mods/coast.zip")
    try folder.write("log", to: "user/beamng.log")
    let archive = folder.url.appending(path: "backup.zip")
    try SaveBackup.create(from: user, to: archive)

    try folder.write("two", to: "user/settings/settings.json")
    try folder.write("added", to: "user/settings/new.json")
    try SaveBackup.restore(archive, to: user, replaced: folder.url.appending(path: "replaced"))
    #expect(folder.read("user/settings/settings.json") == "one")
    #expect(folder.read("user/vehicles/etk/my.pc") == "car")
    #expect(folder.read("user/mods/coast.zip") == "mod")
    #expect(folder.read("replaced/settings/settings.json") == "two")
    #expect(folder.read("replaced/settings/new.json") == "added")
    #expect(!folder.exists("user/beammac-backup.json"))
  }

  @Test func foreignArchiveChangesNothing() throws {
    let folder = try TestFolder()
    try folder.write("mine", to: "user/settings/settings.json")
    try folder.write("x", to: "other/settings/settings.json")
    let zip = Process()
    zip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
    zip.arguments = ["-c", "-k", "--keepParent", folder.url.appending(path: "other").path, folder.url.appending(path: "o.zip").path]
    try zip.run()
    zip.waitUntilExit()
    #expect(throws: SaveBackup.Failure.notABackup) {
      try SaveBackup.restore(
        folder.url.appending(path: "o.zip"), to: folder.url.appending(path: "user"),
        replaced: folder.url.appending(path: "replaced"))
    }
    #expect(folder.read("user/settings/settings.json") == "mine")
  }

  // MARK: Move

  private func installation(in folder: TestFolder) throws -> URL {
    try folder.write("wine", to: "old/engines/BeamNG.app/wine")
    try folder.write("game", to: "old/data/prefix/drive_c/game.exe")
    try folder.write("mine", to: "old/README.md")
    let devices = folder.url.appending(path: "old/data/prefix/dosdevices")
    try FileManager.default.createDirectory(at: devices, withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(atPath: devices.appending(path: "z:").path, withDestinationPath: "/")
    return folder.url.appending(path: "old")
  }

  @Test(arguments: [true, false]) func moveTakesOnlyOurFolders(copyAlways: Bool) async throws {
    let folder = try TestFolder()
    let old = try installation(in: folder)
    let new = folder.url.appending(path: "disk/BeamMac")
    try await DataMover.move(from: old, to: new, copyAlways: copyAlways) { _ in }
    #expect(folder.exists("old/engines") == copyAlways)
    DataMover.removeOld(old)
    #expect(folder.read("disk/BeamMac/data/prefix/drive_c/game.exe") == "game")
    // A followed link would have copied the whole disk.
    #expect(try FileManager.default.destinationOfSymbolicLink(atPath: new.appending(path: "data/prefix/dosdevices/z:").path) == "/")
    #expect(!folder.exists("old/data"))
    #expect(folder.read("old/README.md") == "mine")
  }

  @Test func moveRefusesTakenAndNestedFolders() throws {
    let folder = try TestFolder()
    let old = try installation(in: folder)
    try folder.write("x", to: "taken/data/prefix/system.reg")
    #expect(throws: DataMover.Failure.targetNotEmpty) {
      try DataMover.check(from: old, to: folder.url.appending(path: "taken"), needed: 0)
    }
    #expect(throws: DataMover.Failure.sameFolder) { try DataMover.check(from: old, to: old, needed: 0) }
    #expect(throws: DataMover.Failure.sameFolder) {
      try DataMover.check(from: old, to: old.appending(path: "data/new"), needed: 0)
    }
  }

  // MARK: Engine

  @Test func previousEngineComesBackAndForth() throws {
    let folder = try TestFolder()
    let archive = EngineArchive(root: folder.url)
    try archive.keepCurrent()
    #expect(!archive.hasPrevious)
    try folder.write("one", to: "engines/BeamNG.app/version")
    try archive.keepCurrent()
    try folder.write("two", to: "engines/BeamNG.app/version")
    try archive.goBack()
    #expect(folder.read("engines/BeamNG.app/version") == "one")
    try archive.goBack()
    #expect(folder.read("engines/BeamNG.app/version") == "two")
  }

  // MARK: Report

  @Test func reportNamesNobody() {
    let report = Report(
      version: "1", system: "macOS", mac: "M4", state: "ready",
      failure: ScriptMessage(kind: .error, id: "download.write", text: "Cannot write /Users/annaberg/Library", values: ["path": "/Users/annaberg/x"]),
      settings: [("profile", "smooth")], mods: 2,
      log: [
        #"C:\users\annaberg\AppData\Local"#, "AccountName: racer77", "login of 76561198012345678", "mail anna@example.org",
        "Anna Berg logged in",
      ],
      userName: "annaberg", fullName: "Anna Berg")
    let text = report.text
    for secret in ["annaberg", "Anna Berg", "racer77", "76561198012345678", "anna@example.org"] {
      #expect(!text.localizedCaseInsensitiveContains(secret), "\(secret)")
    }
    #expect(text.contains("download.write"))
  }
}
