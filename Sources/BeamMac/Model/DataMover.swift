import Foundation

/// Moves Wine, Steam and BeamNG to another folder or disk. The old files stay
/// until the copy is complete and checked.
enum DataMover {
  enum Failure: Error, Equatable {
    case sameFolder
    case targetNotEmpty
    case unsupportedDisk
    case notWritable
    case noSpace(needed: Int64, free: Int64)
    case incomplete
    case copy(String)
  }

  /// A checkout may be the root too, so only these three ever move.
  static let folders = ["engines", "downloads", "data"]
  private static let reserve: Int64 = 5_000_000_000

  struct Content: Equatable {
    var files = 0
    var links = 0
    var bytes: Int64 = 0
  }

  static func content(of root: URL) -> Content {
    var result = Content()
    let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
    for folder in folders {
      guard let walker = FileManager.default.enumerator(
        at: root.appending(path: folder), includingPropertiesForKeys: Array(keys))
      else { continue }
      for case let url as URL in walker {
        guard let values = try? url.resourceValues(forKeys: keys) else { continue }
        if values.isSymbolicLink == true {
          result.links += 1
        } else if values.isRegularFile == true {
          result.files += 1
          result.bytes += Int64(values.fileSize ?? 0)
        }
      }
    }
    return result
  }

  static func check(from source: URL, to target: URL, needed: Int64) throws {
    let fm = FileManager.default
    let from = source.standardizedFileURL.resolvingSymlinksInPath().path
    let to = target.standardizedFileURL.resolvingSymlinksInPath().path
    guard from != to, !to.hasPrefix(from + "/data"), !to.hasPrefix(from + "/engines"), !to.hasPrefix(from + "/downloads")
    else { throw Failure.sameFolder }
    if folders.contains(where: { fm.fileExists(atPath: target.appending(path: $0).path) }) { throw Failure.targetNotEmpty }

    var parent = target
    while !fm.fileExists(atPath: parent.path), parent.pathComponents.count > 1 { parent.deleteLastPathComponent() }
    guard fm.isWritableFile(atPath: parent.path) else { throw Failure.notWritable }
    let values = try parent.resourceValues(forKeys: [
      .volumeSupportsSymbolicLinksKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
    ])
    // Wine needs links and Unix permissions, which exFAT and NTFS do not have.
    guard values.volumeSupportsSymbolicLinks == true else { throw Failure.unsupportedDisk }
    if sameVolume(source, parent) { return }
    // External disks report 0 for the "important usage" value.
    let free = max(values.volumeAvailableCapacityForImportantUsage ?? 0, Int64(values.volumeAvailableCapacity ?? 0))
    guard free >= needed + reserve else { throw Failure.noSpace(needed: needed + reserve, free: free) }
  }

  /// Copies everything, or renames it on the same disk. The caller switches to
  /// the new folder and then calls `removeOld`.
  static func move(
    from source: URL, to target: URL, copyAlways: Bool = false,
    progress: @escaping @Sendable (Double) -> Void
  ) async throws {
    let before = content(of: source)
    try check(from: source, to: target, needed: before.bytes)
    let fm = FileManager.default
    try fm.createDirectory(at: target, withIntermediateDirectories: true)
    let present = folders.filter { fm.fileExists(atPath: source.appending(path: $0).path) }

    if !copyAlways, sameVolume(source, target) {
      var moved: [String] = []
      do {
        for folder in present {
          try fm.moveItem(at: source.appending(path: folder), to: target.appending(path: folder))
          moved.append(folder)
        }
      } catch {
        for folder in moved {
          try? fm.moveItem(at: target.appending(path: folder), to: source.appending(path: folder))
        }
        throw error
      }
      progress(1)
      return
    }

    let watcher = Task.detached {
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(2))
        progress(min(0.99, Double(content(of: target).bytes) / Double(max(before.bytes, 1))))
      }
    }
    defer { watcher.cancel() }
    do {
      for folder in present {
        try Task.checkCancellation()
        try await ditto(source.appending(path: folder), target.appending(path: folder))
      }
      guard content(of: target) == before else { throw Failure.incomplete }
    } catch {
      for folder in present { try? fm.removeItem(at: target.appending(path: folder)) }
      try? removeIfEmpty(target)
      throw error
    }
    progress(1)
  }

  static func removeOld(_ source: URL) {
    for folder in folders { try? FileManager.default.removeItem(at: source.appending(path: folder)) }
    try? removeIfEmpty(source)
  }

  private static func removeIfEmpty(_ folder: URL) throws {
    let fm = FileManager.default
    guard try fm.contentsOfDirectory(atPath: folder.path).allSatisfy({ $0 == ".DS_Store" }) else { return }
    try fm.removeItem(at: folder)
  }

  private static func sameVolume(_ a: URL, _ b: URL) -> Bool {
    let volume = { (url: URL) in try? url.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier }
    guard let first = volume(a), let second = volume(b) else { return false }
    return first.isEqual(second)
  }

  /// ditto copies links as links; the prefix has absolute ones in dosdevices.
  private static func ditto(_ source: URL, _ target: URL) async throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
    process.arguments = [source.path, target.path]
    let pipe = Pipe()
    process.standardError = pipe
    let box = ProcessBox(process)
    try await withTaskCancellationHandler {
      let status: Int32 = try await withCheckedThrowingContinuation { continuation in
        process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
        do { try process.run() } catch {
          process.terminationHandler = nil
          continuation.resume(throwing: error)
        }
      }
      try Task.checkCancellation()
      guard status == 0 else {
        let message = String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
        throw Failure.copy(message.split(separator: "\n").first.map(String.init) ?? "")
      }
    } onCancel: {
      box.terminate()
    }
  }

  private final class ProcessBox: @unchecked Sendable {
    private let process: Process
    init(_ process: Process) { self.process = process }
    func terminate() { if process.isRunning { process.terminate() } }
  }
}
