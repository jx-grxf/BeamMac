import Foundation

/// Saves and settings from BeamNG's user folder as one ZIP file.
enum SaveBackup {
  enum Failure: Error, Equatable {
    case nothingToSave
    case notABackup
    case archive(String)
  }

  /// Mods have their own page and are large; the rest is rebuilt by the game.
  static let skipped: Set<String> = ["mods", "temp", "telemetry", "cache", "knownFiles.json", "db.json"]
  private static let folderName = "BeamNG Backup"
  private static let markerName = "beammac-backup.json"

  static func isIncluded(_ name: String) -> Bool {
    !skipped.contains(name) && !name.hasPrefix(".") && !name.hasSuffix(".log") && !name.hasPrefix("cache.")
  }

  static func create(from userFolder: URL, to archive: URL) throws {
    let fm = FileManager.default
    let names = ((try? fm.contentsOfDirectory(atPath: userFolder.path)) ?? []).filter(isIncluded)
    guard !names.isEmpty else { throw Failure.nothingToSave }

    let staging = try temporaryFolder()
    defer { try? fm.removeItem(at: staging) }
    let folder = staging.appending(path: folderName)
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    for name in names {
      try fm.copyItem(at: userFolder.appending(path: name), to: folder.appending(path: name))
    }
    let marker = ["version": "1", "created": Date.now.formatted(.iso8601)]
    try JSONEncoder().encode(marker).write(to: folder.appending(path: markerName))

    // Written next to the target first, so a full disk leaves an older backup alone.
    let partial = archive.appendingPathExtension("partial")
    try? fm.removeItem(at: partial)
    do {
      try ditto(["-c", "-k", "--keepParent", folder.path, partial.path])
      if fm.fileExists(atPath: archive.path) { try fm.removeItem(at: archive) }
      try fm.moveItem(at: partial, to: archive)
    } catch {
      try? fm.removeItem(at: partial)
      throw error
    }
  }

  /// Puts the files back. What they replace moves to <replaced>, so a wrong
  /// backup is not the end of the newer saves.
  static func restore(_ archive: URL, to userFolder: URL, replaced: URL) throws {
    let fm = FileManager.default
    let staging = try temporaryFolder()
    defer { try? fm.removeItem(at: staging) }
    try ditto(["-x", "-k", archive.path, staging.path])
    let folder = staging.appending(path: folderName)
    guard fm.fileExists(atPath: folder.appending(path: markerName).path) else { throw Failure.notABackup }

    try fm.createDirectory(at: userFolder, withIntermediateDirectories: true)
    try fm.createDirectory(at: replaced, withIntermediateDirectories: true)
    for name in try fm.contentsOfDirectory(atPath: folder.path) where isIncluded(name) && name != markerName {
      let target = userFolder.appending(path: name)
      let old = replaced.appending(path: name)
      if fm.fileExists(atPath: target.path) { try fm.moveItem(at: target, to: old) }
      do {
        try fm.copyItem(at: folder.appending(path: name), to: target)
      } catch {
        try? fm.removeItem(at: target)
        if fm.fileExists(atPath: old.path) { try? fm.moveItem(at: old, to: target) }
        throw error
      }
    }
  }

  private static func temporaryFolder() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "BeamMac-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  private static func ditto(_ arguments: [String]) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
    process.arguments = arguments
    let pipe = Pipe()
    process.standardError = pipe
    process.standardOutput = FileHandle.nullDevice
    try process.run()
    let message = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw Failure.archive(String(decoding: message, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }
  }
}
