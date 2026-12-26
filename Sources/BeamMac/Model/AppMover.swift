import AppKit

/// Offers to copy BeamMac into Applications when it was opened right out of the
/// DMG. It would run from there, but it is gone after a restart and cannot
/// install updates.
@MainActor
enum AppMover {
  /// A DMG is read-only, and so is the place macOS runs a quarantined app from.
  static func isOnDiskImage(_ url: URL) -> Bool {
    (try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly == true
  }

  /// True when the copy is opening and this one is about to quit.
  static func offer() async -> Bool {
    let source = Bundle.main.bundleURL
    guard isOnDiskImage(source), Questions.moveToApplications.ask() != nil else { return false }
    do {
      let target = try install(source, into: folder())
      let configuration = NSWorkspace.OpenConfiguration()
      configuration.createsNewApplicationInstance = true
      try await NSWorkspace.shared.openApplication(at: target, configuration: configuration)
      NSApp.terminate(nil)
      return true
    } catch {
      Ask.tell("BeamMac could not be copied", "Drag it into Applications in the window of the DMG. \(error.localizedDescription)")
      return false
    }
  }

  /// Without administrator rights only the user's own folder is writable.
  private static func folder() throws -> URL {
    let manager = FileManager.default
    let shared = URL(filePath: "/Applications", directoryHint: .isDirectory)
    if manager.isWritableFile(atPath: shared.path) { return shared }
    let own = manager.homeDirectoryForCurrentUser.appending(path: "Applications", directoryHint: .isDirectory)
    try manager.createDirectory(at: own, withIntermediateDirectories: true)
    return own
  }

  /// An older version goes to the Trash, and only once the new copy is complete.
  static func install(_ source: URL, into folder: URL) throws -> URL {
    let manager = FileManager.default
    let target = folder.appending(path: source.lastPathComponent)
    let copy = folder.appending(path: ".\(UUID().uuidString).app")
    do {
      try manager.copyItem(at: source, to: copy)
      // macOS has checked this app already. With the mark still on it, it would
      // run the copy from a read-only place again.
      removexattr(copy.path, "com.apple.quarantine", XATTR_NOFOLLOW)
      if manager.fileExists(atPath: target.path) { try manager.trashItem(at: target, resultingItemURL: nil) }
      try manager.moveItem(at: copy, to: target)
    } catch {
      try? manager.removeItem(at: copy)
      throw error
    }
    return target
  }
}
