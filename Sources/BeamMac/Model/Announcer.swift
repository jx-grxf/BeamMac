import AppKit
import UserNotifications

/// Tells the user about the end of a long wait: a notification while BeamMac is
/// in the background, and the progress on the Dock icon.
@MainActor
final class Announcer {
  enum Message: Equatable, Sendable {
    case gameReady, gameUpdated, loginNeeded, setupStopped
  }

  private var last: Stage?
  private let dock = DockProgress()

  /// What is worth a notification when the stage changes.
  nonisolated static func message(from old: Stage?, to new: Stage, failed: Bool) -> Message? {
    guard let old, old != new else { return nil }
    switch (old, new) {
    case (.downloading, .ready): return .gameReady
    case (.updatingGame, .ready): return .gameUpdated
    case (.installing, _) where failed: return .setupStopped
    case (.installing, .steamLogin), (.steamBusy, .steamLogin): return .loginNeeded
    default: return nil
    }
  }

  func update(stage: Stage, situation: Situation, failed: Bool, notifies: Bool) {
    let message = Self.message(from: last, to: stage, failed: failed)
    last = stage
    if case .working(let fraction?) = situation.turn, stage != .starting {
      dock.show(fraction)
    } else {
      dock.hide()
    }
    guard let message, notifies, !NSApp.isActive else { return }
    Task { await Self.post(message) }
  }

  /// Asked for when the first long wait begins, so the reason is on screen.
  static func requestPermission() {
    // Without a bundle, as in tests, the notification center traps.
    guard Bundle.main.bundleIdentifier != nil else { return }
    Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
  }

  // Two functions instead of tuples: the compiler collects no strings from those.
  private static func title(of message: Message) -> LocalizedStringResource {
    switch message {
    case .gameReady: "BeamNG.drive is ready"
    case .gameUpdated: "BeamNG.drive is up to date"
    case .loginNeeded: "Log in to Steam"
    case .setupStopped: "Setup stopped"
    }
  }

  private static func body(of message: Message) -> LocalizedStringResource {
    switch message {
    case .gameReady: "The download is done. You can drive now."
    case .gameUpdated: "The update is installed. You can drive now."
    case .loginNeeded: "BeamMac continues on its own afterwards."
    case .setupStopped: "Open BeamMac to see why and try again."
    }
  }

  private static func post(_ message: Message) async {
    guard Bundle.main.bundleIdentifier != nil else { return }
    let content = UNMutableNotificationContent()
    content.title = String(localized: title(of: message))
    content.body = String(localized: body(of: message))
    content.sound = .default
    try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "stage", content: content, trigger: nil))
  }
}

/// A progress bar across the lower part of the Dock icon.
@MainActor
private final class DockProgress {
  private var shown: Double?

  func show(_ fraction: Double) {
    // Each redraw goes through the Dock, so only when a pixel changes.
    let rounded = (fraction * 100).rounded() / 100
    guard rounded != shown else { return }
    shown = rounded
    let tile = NSApp.dockTile
    let view = tile.contentView as? DockProgressView ?? DockProgressView(frame: NSRect(origin: .zero, size: tile.size))
    view.fraction = rounded
    tile.contentView = view
    tile.display()
  }

  func hide() {
    guard shown != nil else { return }
    shown = nil
    NSApp.dockTile.contentView = nil
    NSApp.dockTile.display()
  }
}

private final class DockProgressView: NSView {
  var fraction = 0.0

  override func draw(_ dirtyRect: NSRect) {
    NSApp.applicationIconImage.draw(in: bounds)
    let height = bounds.height * 0.11
    let track = NSRect(x: bounds.width * 0.14, y: bounds.height * 0.13, width: bounds.width * 0.72, height: height)
    NSColor.black.withAlphaComponent(0.65).setFill()
    NSBezierPath(roundedRect: track, xRadius: height / 2, yRadius: height / 2).fill()
    var bar = track.insetBy(dx: 2, dy: 2)
    bar.size.width = max(bar.height, bar.width * fraction)
    NSColor.white.setFill()
    NSBezierPath(roundedRect: bar, xRadius: bar.height / 2, yRadius: bar.height / 2).fill()
  }
}
