import AppKit
import SwiftUI

/// Lets the one window grow into the full view and shrink back around its top
/// center. SwiftUI only enforces the sizes the content allows and would keep the
/// top left corner.
struct WindowFitter: NSViewRepresentable {
  var isExpanded: Bool

  private static let defaultSize = NSSize(width: 940, height: 680)
  private static let sizeKey = "fullWindowSize"

  @MainActor
  final class Coordinator {
    var isExpanded: Bool?
    var observer: (any NSObjectProtocol)?

    func stopWaiting() {
      observer.map(NotificationCenter.default.removeObserver)
      observer = nil
    }
  }

  func makeCoordinator() -> Coordinator { Coordinator() }

  func makeNSView(context: Context) -> NSView { NSView() }

  func updateNSView(_ view: NSView, context: Context) {
    let previous = context.coordinator.isExpanded
    guard previous != isExpanded else { return }
    context.coordinator.isExpanded = isExpanded
    let old = view.window?.frame
    if previous == true, let old {
      UserDefaults.standard.set(NSStringFromSize(old.size), forKey: Self.sizeKey)
    }
    let coordinator = context.coordinator
    coordinator.stopWaiting()
    // After SwiftUI has laid out the new content.
    DispatchQueue.main.async { [isExpanded] in
      guard let window = view.window else { return }
      window.titlebarSeparatorStyle = isExpanded ? .automatic : .none
      if isExpanded {
        Self.grow(window, from: old)
      } else if let old {
        Self.recenter(window, on: old, coordinator)
      } else {
        window.center()
      }
    }
  }

  @MainActor
  private static func grow(_ window: NSWindow, from old: NSRect?) {
    let saved = UserDefaults.standard.string(forKey: sizeKey).map(NSSizeFromString) ?? .zero
    let size = saved.width > 0 ? saved : defaultSize
    guard let old else {
      window.setFrame(NSRect(origin: window.frame.origin, size: size), display: true)
      return window.center()
    }
    var frame = NSRect(x: old.midX - size.width / 2, y: old.maxY - size.height, width: size.width, height: size.height)
    if let visible = (window.screen ?? NSScreen.main)?.visibleFrame {
      frame.size.width = min(frame.width, visible.width)
      frame.size.height = min(frame.height, visible.height)
      frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - frame.width)
      frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - frame.height)
    }
    window.setFrame(frame, display: true, animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
  }

  /// SwiftUI shrinks the window to its content by itself, some time later, and
  /// keeps the top left corner.
  @MainActor
  private static func recenter(_ window: NSWindow, on old: NSRect, _ coordinator: Coordinator) {
    let move: @MainActor @Sendable () -> Void = {
      let frame = window.frame
      window.setFrameOrigin(NSPoint(x: old.midX - frame.width / 2, y: old.maxY - frame.height))
    }
    if window.frame.width < old.width { return move() }
    coordinator.observer = NotificationCenter.default.addObserver(
      forName: NSWindow.didResizeNotification, object: window, queue: .main
    ) { _ in
      MainActor.assumeIsolated {
        guard window.frame.width < old.width else { return }
        coordinator.stopWaiting()
        move()
      }
    }
  }
}
