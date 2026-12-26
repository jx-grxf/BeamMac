import Foundation
import Observation

struct Mod: Identifiable, Hashable, Sendable {
  let url: URL
  let size: Int64
  let modified: Date
  /// Off mods stay in the folder; the game skips them.
  var isOn = true
  /// Downloaded from the mod browser inside the game.
  var isFromGame = false
  /// The end of the ZIP is missing, which is what a cut-off download looks like.
  var isDamaged = false

  var id: URL { url }
  var name: String { url.deletingPathExtension().lastPathComponent }
  /// BeamNG's name for the mod in db.json.
  var key: String { name.lowercased() }
}

@MainActor
@Observable
final class ModLibrary {
  private(set) var folder: URL?
  private(set) var mods: [Mod] = []
  private(set) var lastError: LocalizedStringResource?

  var totalSize: Int64 { mods.reduce(0) { $0 + $1.size } }

  func reload(home: BeamMacHome) async {
    let found = await Task.detached { () -> (URL?, [Mod]) in
      guard let folder = home.modsDirectory() else { return (nil, []) }
      return (folder, ModFolder(url: folder).read())
    }.value
    (folder, mods) = found
  }

  func add(_ urls: [URL], home: BeamMacHome) async {
    guard let folder else { return }
    lastError = nil
    for source in urls where source.pathExtension.lowercased() == "zip" {
      let scoped = source.startAccessingSecurityScopedResource()
      defer { if scoped { source.stopAccessingSecurityScopedResource() } }
      do {
        try await Task.detached { try ModFolder(url: folder).add(source) }.value
      } catch {
        lastError = "\(source.lastPathComponent) could not be copied: \(error.localizedDescription)"
      }
    }
    await reload(home: home)
  }

  func setOn(_ isOn: Bool, _ changed: [Mod], home: BeamMacHome) async {
    guard let folder else { return }
    lastError = nil
    do {
      try ModFolder(url: folder).setOn(isOn, changed)
    } catch {
      lastError = "The list of mods could not be changed: \(error.localizedDescription)"
    }
    await reload(home: home)
  }

  func trash(_ mods: [Mod], home: BeamMacHome) async {
    lastError = nil
    for mod in mods {
      do {
        try FileManager.default.trashItem(at: mod.url, resultingItemURL: nil)
      } catch {
        lastError = "\(mod.name) could not be moved to the Trash: \(error.localizedDescription)"
      }
    }
    await reload(home: home)
  }

  #if DEBUG
    func setSample(folder: URL?, mods: [Mod]) { (self.folder, self.mods) = (folder, mods) }
  #endif
}

/// The mods folder on disk. BeamNG keeps which mods are on in db.json and reads
/// it at the start; while it runs it overwrites the file.
struct ModFolder: Sendable {
  let url: URL

  private var database: URL { url.appending(path: "db.json") }

  func read() -> [Mod] {
    let entries = (try? readDatabase())?["mods"] as? [String: Any] ?? [:]
    let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
    // Mods from the game's own browser are in repo/, BeamMP's in multiplayer/
    // belong to a server and come and go with it.
    let places = [(url, false), (url.appending(path: "repo"), true)]
    let mods = places.flatMap { place, fromGame in
      ((try? FileManager.default.contentsOfDirectory(
        at: place, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])) ?? [])
        .filter { $0.pathExtension.lowercased() == "zip" }
        .map { file in
          let values = try? file.resourceValues(forKeys: keys)
          var mod = Mod(
            url: file, size: Int64(values?.fileSize ?? 0), modified: values?.contentModificationDate ?? .distantPast)
          mod.isOn = (entries[mod.key] as? [String: Any])?["active"] as? Bool ?? true
          mod.isFromGame = fromGame
          mod.isDamaged = !Self.isCompleteZIP(file)
          return mod
        }
    }
    return mods.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  /// A copy that fails halfway must not cost the version that was there.
  func add(_ source: URL) throws {
    let fm = FileManager.default
    let target = url.appending(path: source.lastPathComponent)
    guard source.standardizedFileURL != target.standardizedFileURL else { return }
    let partial = url.appending(path: ".\(source.lastPathComponent).partial")
    try? fm.removeItem(at: partial)
    do {
      try fm.copyItem(at: source, to: partial)
      if fm.fileExists(atPath: target.path) {
        _ = try fm.replaceItemAt(target, withItemAt: partial)
      } else {
        try fm.moveItem(at: partial, to: target)
      }
    } catch {
      try? fm.removeItem(at: partial)
      throw error
    }
  }

  func setOn(_ isOn: Bool, _ mods: [Mod]) throws {
    var root = try readDatabase()
    var entries = root["mods"] as? [String: Any] ?? [:]
    for mod in mods {
      var entry = entries[mod.key] as? [String: Any] ?? newEntry(for: mod)
      entry["active"] = isOn
      entries[mod.key] = entry
    }
    root["mods"] = entries
    let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    try data.write(to: database, options: .atomic)
  }

  private func newEntry(for mod: Mod) -> [String: Any] {
    let folder = mod.isFromGame ? "/mods/repo/" : "/mods/"
    let file = mod.url.lastPathComponent
    return [
      "modname": mod.key, "filename": file, "dirname": folder, "fullpath": folder + file, "modType": "unknown",
      "dateAdded": Int(Date.now.timeIntervalSince1970),
    ]
  }

  private func readDatabase() throws -> [String: Any] {
    guard FileManager.default.fileExists(atPath: database.path) else { return ["header": ["version": 1.1], "mods": [:]] }
    var data = try Data(contentsOf: database)
    if data.starts(with: [0xEF, 0xBB, 0xBF]) { data.removeFirst(3) }
    guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return root
  }

  /// A ZIP ends with its directory's end record, at most 64 KB of comment later.
  static func isCompleteZIP(_ file: URL) -> Bool {
    guard let handle = try? FileHandle(forReadingFrom: file) else { return false }
    defer { try? handle.close() }
    let size = (try? handle.seekToEnd()) ?? 0
    guard size >= 22 else { return false }
    try? handle.seek(toOffset: size - min(size, 65_557))
    let tail = (try? handle.readToEnd()) ?? Data()
    return tail.range(of: Data([0x50, 0x4B, 0x05, 0x06]), options: .backwards) != nil
  }
}
