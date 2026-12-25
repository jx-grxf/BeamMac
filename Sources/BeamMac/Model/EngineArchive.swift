import Foundation

/// Keeps the engine from before an update, so a version that does not work can
/// be taken back. On APFS the copy is a clone and takes no extra space.
struct EngineArchive {
  let engines: URL
  let previous: URL

  /// In downloads, so removing BeamMac removes it as well.
  init(root: URL) {
    engines = root.appending(path: "engines")
    previous = root.appending(path: "downloads/previous-engine")
  }

  var hasPrevious: Bool { FileManager.default.fileExists(atPath: previous.appending(path: "BeamNG.app").path) }

  func keepCurrent() throws {
    let fm = FileManager.default
    guard fm.fileExists(atPath: engines.appending(path: "BeamNG.app").path) else { return }
    let partial = previous.appendingPathExtension("partial")
    try? fm.removeItem(at: partial)
    try fm.createDirectory(at: previous.deletingLastPathComponent(), withIntermediateDirectories: true)
    try fm.copyItem(at: engines, to: partial)
    if fm.fileExists(atPath: previous.path) { try fm.removeItem(at: previous) }
    try fm.moveItem(at: partial, to: previous)
  }

  /// Swaps the two, so going back can itself be undone.
  func goBack() throws {
    let fm = FileManager.default
    guard hasPrevious else { return }
    let current = previous.appendingPathExtension("swap")
    try? fm.removeItem(at: current)
    try fm.moveItem(at: engines, to: current)
    do {
      try fm.moveItem(at: previous, to: engines)
    } catch {
      try? fm.moveItem(at: current, to: engines)
      throw error
    }
    try fm.moveItem(at: current, to: previous)
  }
}
