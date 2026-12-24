import AppKit
import SwiftUI

struct ShowSettings {
  var open: @MainActor () -> Void = {}
  @MainActor func callAsFunction() { open() }
}

private struct ShowSettingsKey: EnvironmentKey {
  static let defaultValue: ShowSettings? = nil
}

extension EnvironmentValues {
  /// Stands in for openSettings, which needs a Settings scene.
  var showSettings: ShowSettings? {
    get { self[ShowSettingsKey.self] }
    set { self[ShowSettingsKey.self] = newValue }
  }
}

/// Draws itself as the active window while it stays behind everything else.
private final class ShotWindow: NSWindow {
  override var isKeyWindow: Bool { true }
  override var isMainWindow: Bool { true }
  // AppKit draws title bar and controls by these private values.
  @objc(hasKeyAppearance) var hasKeyAppearance: Bool { true }
  @objc(hasMainAppearance) var hasMainAppearance: Bool { true }
  @objc(_hasActiveAppearance) var hasActiveAppearance: Bool { true }
  @objc(_hasActiveControls) var hasActiveControls: Bool { true }
}

@MainActor
final class LabDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private let model = LabModel(stage: .welcome)
  private var windows: [String: NSWindow] = [:]

  func applicationWillFinishLaunching(_ notification: Notification) {
    let arguments = CommandLine.arguments
    let taking = arguments.contains("--shots")
    NSApp.setActivationPolicy(taking ? .accessory : .regular)
    NSApp.applicationIconImage = NSImage(named: "IconLight")
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    let arguments = CommandLine.arguments
    if let index = arguments.firstIndex(of: "--shots"), arguments.indices.contains(index + 1) {
      let directory = URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
      Task {
        await takeShots(into: directory)
        NSApp.terminate(nil)
      }
    } else {
      NSApp.mainMenu = makeMenu()
      show("a", compactRoot(model), size: nil)
      show("b", workspaceRoot(model), size: NSSize(width: 940, height: 660))
      NSApp.activate()
    }
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    !CommandLine.arguments.contains("--shots")
  }

  // MARK: Interactive

  private func compactRoot(_ model: LabModel) -> some View {
    CompactWindow()
      .environment(model)
      .environment(\.showSettings, ShowSettings { [weak self] in
        guard let self else { return }
        if windows["a-settings"] == nil {
          windows["a-settings"] = compactSettings(.general, model, fullHeight: false, type: NSWindow.self)
        }
        windows["a-settings"]?.isReleasedWhenClosed = false
        windows["a-settings"]?.makeKeyAndOrderFront(nil)
      })
  }

  private func workspaceRoot(_ model: LabModel) -> some View {
    WorkspaceWindow()
      .environment(model)
      .environment(\.showSettings, ShowSettings { [weak self] in
        guard let self else { return }
        show("b-settings", WorkspaceSettings(page: .general).environment(model), size: NSSize(width: 780, height: 620))
      })
  }

  private func show(
    _ name: String, _ root: some View, size: NSSize?
  ) {
    let window = windows[name] ?? makeWindow(root, size: size, type: NSWindow.self)
    windows[name] = window
    window.isReleasedWhenClosed = false
    window.makeKeyAndOrderFront(nil)
  }

  private func makeWindow(
    _ root: some View, size: NSSize?, type: NSWindow.Type
  ) -> NSWindow {
    let window = type.init(
      contentRect: NSRect(origin: .zero, size: size ?? NSSize(width: 480, height: 400)),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    let host = NSHostingController(rootView: root)
    host.sceneBridgingOptions = [.title, .toolbars]
    window.contentViewController = host
    window.toolbarStyle = .unified
    window.titlebarAppearsTransparent = true
    if let size { window.setContentSize(size) } else { window.styleMask.remove(.resizable) }
    window.center()
    return window
  }

  private func compactSettings(
    _ page: SettingsPage, _ model: LabModel, fullHeight: Bool, type: NSWindow.Type
  ) -> NSWindow {
    let tabs = NSTabViewController()
    tabs.tabStyle = .toolbar
    for entry in SettingsPage.allCases {
      let host = NSHostingController(
        rootView: CompactSettingsPage(page: entry, fullHeight: fullHeight).environment(model)
          .environment(\.controlActiveState, .key))
      host.sizingOptions = .preferredContentSize
      host.title = String(localized: entry.title)
      let item = NSTabViewItem(viewController: host)
      item.label = String(localized: entry.title)
      item.image = NSImage(systemSymbolName: entry.symbol, accessibilityDescription: nil)
      tabs.addTabViewItem(item)
    }
    let window = type.init(
      contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    window.contentViewController = tabs
    window.toolbarStyle = .preference
    tabs.selectedTabViewItemIndex = SettingsPage.allCases.firstIndex(of: page) ?? 0
    window.center()
    return window
  }

  private func makeMenu() -> NSMenu {
    let bar = NSMenu()
    let appMenu = NSMenu()
    appMenu.addItem(withTitle: "Quit DesignLab", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    let states = NSMenu(title: "State")
    for (index, stage) in Stage.allCases.enumerated() {
      let item = states.addItem(
        withTitle: stage.rawValue, action: #selector(selectStage(_:)), keyEquivalent: index < 9 ? "\(index + 1)" : "0")
      item.target = self
      item.representedObject = stage.rawValue
    }
    for menu in [appMenu, states] {
      let item = NSMenuItem()
      item.submenu = menu
      bar.addItem(item)
    }
    return bar
  }

  @objc private func selectStage(_ sender: NSMenuItem) {
    guard let name = sender.representedObject as? String, let stage = Stage(rawValue: name) else { return }
    model.stage = stage
  }

  // MARK: Pictures

  private func takeShots(into directory: URL) async {
    let only = value(after: "--only")?.components(separatedBy: ",")
    for appearance in [NSAppearance.Name.aqua, .darkAqua] {
      let suffix = appearance == .aqua ? "light" : "dark"
      for stage in Stage.allCases {
        let model = LabModel(stage: stage)
        await shoot(compactRoot(model), size: nil, "richtung-a/\(stage.rawValue)-\(suffix)", appearance, directory, only)
        await shoot(
          workspaceRoot(model), size: NSSize(width: 940, height: 660), "richtung-b/\(stage.rawValue)-\(suffix)",
          appearance, directory, only)
      }
      for page in SettingsPage.allCases {
        let model = LabModel(stage: .ready)
        await shoot(
          compactSettings(page, model, fullHeight: false, type: ShotWindow.self),
          "richtung-a/settings-\(page.rawValue)-\(suffix)", appearance, directory, only)
        await shoot(
          WorkspaceSettings(page: page).environment(model), size: NSSize(width: 780, height: 640),
          "richtung-b/settings-\(page.rawValue)-\(suffix)", appearance, directory, only)
        guard page == .about || page == .advanced else { continue }
        await shoot(
          compactSettings(page, model, fullHeight: true, type: ShotWindow.self),
          "richtung-a/settings-\(page.rawValue)-full-\(suffix)", appearance, directory, only)
        await shoot(
          WorkspaceSettings(page: page).environment(model), size: NSSize(width: 780, height: 1000),
          "richtung-b/settings-\(page.rawValue)-full-\(suffix)", appearance, directory, only)
      }
    }
  }

  private func value(after flag: String) -> String? {
    let arguments = CommandLine.arguments
    guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
    return arguments[index + 1]
  }

  private func shoot(
    _ root: some View, size: NSSize?, _ name: String,
    _ appearance: NSAppearance.Name, _ directory: URL, _ only: [String]?
  ) async {
    await shoot(
      makeWindow(root.environment(\.controlActiveState, .key), size: size, type: ShotWindow.self),
      name, appearance, directory, only)
  }

  /// Photographs one window by its number, so nothing else on the screen is in the picture.
  private func shoot(
    _ window: NSWindow, _ name: String, _ appearance: NSAppearance.Name, _ directory: URL, _ only: [String]?
  ) async {
    if let only, !only.contains(where: { name.hasSuffix($0) }) { return }
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: appearance)
    window.ignoresMouseEvents = true
    window.orderBack(nil)
    try? await Task.sleep(for: .milliseconds(900))

    let variant = value(after: "--variant").map { "-" + $0 } ?? ""
    let file = directory.appending(path: name + variant + ".png")
    try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    // The window server sometimes has no image yet, so a second try follows.
    for _ in 0..<3 {
      let capture = Process()
      capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
      capture.arguments = ["-x", "-o", "-l", String(window.windowNumber), file.path]
      try? capture.run()
      while capture.isRunning { try? await Task.sleep(for: .milliseconds(30)) }
      if capture.terminationStatus == 0 { break }
      try? await Task.sleep(for: .milliseconds(500))
    }
    print(name, FileManager.default.fileExists(atPath: file.path) ? 0 : 1)
    window.orderOut(nil)
    window.contentViewController = nil
  }
}
