#if DEBUG
import AppKit
import SwiftUI

/// Pictures of every state with sample data, for reviews and the website.
///   BeamMac --shots <directory> [--only ready-dark,about-light] [--variant <name>] [--classic]
/// Never touches the installation: the model gets a folder that does not exist
/// and polls nothing. script/shots.sh runs it with its own bundle id, so the
/// settings stay apart as well.
@MainActor
enum Shots {
  nonisolated static var isRequested: Bool { CommandLine.arguments.contains("--shots") }

  static func run() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let directory = URL(fileURLWithPath: value(after: "--shots") ?? "shots", isDirectory: true)
    Task {
      try? await Task.sleep(for: .milliseconds(300))
      await takeAll(into: directory)
      app.terminate(nil)
    }
    app.run()
  }

  private static func value(after flag: String) -> String? {
    let arguments = CommandLine.arguments
    guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
    return arguments[index + 1]
  }

  // MARK: Samples

  private static let failed = { (error: ScriptError, text: String, values: [String: String]) in
    ScriptMessage(kind: .error, id: error.rawValue, text: text, values: values)
  }

  private static func text(_ english: String, _ german: String) -> String {
    Bundle.main.preferredLocalizations.first == "de" ? german : english
  }

  private static var states: [(String, Facts)] {
    var base = Facts()
    base.freeSpace = 312_000_000_000
    base.steam.state = .ready
    var fresh = base
    fresh.isSetUp = false
    fresh.gameInstalled = false
    fresh.loggedIn = false
    fresh.steam.state = .off
    var noGame = base
    noGame.gameInstalled = false

    func with(_ facts: Facts, _ change: (inout Facts) -> Void) -> Facts {
      var copy = facts
      change(&copy)
      return copy
    }
    return [
      ("welcome", fresh),
      ("rosetta", with(fresh) { $0.rosetta = false }),
      ("low-space", with(fresh) { $0.freeSpace = 41_000_000_000 }),
      ("installing", with(fresh) {
        $0.activity = .setup
        $0.progress = ScriptProgress(step: 2, total: 6, id: .graphics, title: "", percent: 48)
      }),
      ("setup-failed", with(fresh) {
        $0.failedActivity = .setup
        $0.failure = failed(.downloadInterrupted, text(
          "The connection to github.com broke off. The next try continues where it stopped.",
          "Die Verbindung zu github.com ist abgebrochen. Der nächste Versuch macht dort weiter."),
          ["file": "engine.tar.xz", "host": "github.com"])
      }),
      ("steam-login", with(noGame) {
        $0.loggedIn = false
        $0.steam.state = .login
      }),
      ("steam-updating", with(noGame) {
        $0.steam.state = .updating
        $0.steam.updateFraction = 0.4
      }),
      ("game-missing", noGame),
      ("downloading", with(noGame) {
        $0.transfer = GameTransfer(
          downloaded: 23_400_000_000, toDownload: 54_800_000_000, staged: 0, toStage: 60_000_000_000, paused: false)
      }),
      ("ready", base),
      ("updating-game", with(base) {
        $0.transfer = GameTransfer(
          downloaded: 640_000_000, toDownload: 2_100_000_000, staged: 0, toStage: 3_000_000_000, paused: false)
      }),
      ("starting", with(base) {
        $0.activity = .launch
        $0.steam.state = .launching
      }),
      ("steam-question", with(base) {
        $0.activity = .launch
        $0.steam.state = .question
        $0.steam.question = "cloud-conflict"
      }),
      ("running", with(base) { $0.steam.state = .running }),
      ("launch-failed", with(base) {
        $0.failedActivity = .launch
        $0.failure = failed(.launchGameExited, text(
          "BeamNG.drive ended right after the start. A mod is often the reason.",
          "BeamNG.drive ist gleich nach dem Start wieder zugegangen. Oft liegt es an einer Mod."), [:])
      }),
      ("settings-damaged", with(base) {
        $0.failedActivity = .launch
        $0.failure = failed(.settingsUnreadable, "", ["path": "settings.json"])
      }),
      ("app-update", base),
      ("dx12-ready", with(base) { $0.graphics = .dx12 }),
      ("dx12-failed", with(base) {
        $0.graphics = .dx12
        $0.failedActivity = .launch
        $0.failure = failed(.launchGameExited, text(
          "BeamNG closed right after it started.", "BeamNG hat sich gleich nach dem Start beendet."), [:])
      }),
      ("engine-update", with(base) { $0.steam.engineOutdated = true }),
      ("disk-missing", with(fresh) { $0.diskMissing = true }),
      ("moving", with(base) { $0.activity = .move(0.37) }),
      ("tidying", base),
    ]
  }

  private static func model(_ facts: Facts, name: String) -> AppModel {
    let scripts = Bundle.main.resourceURL!.appending(path: "BeamMac")
    let root = name == "disk-missing" ? "/Volumes/Games/BeamMac" : "/Users/Shared/BeamMac Sample"
    let model = AppModel(home: BeamMacHome(scripts: scripts, root: URL(fileURLWithPath: root)))
    model.game.apply(.balanced, launch: model.settings)
    model.setSample(
      facts, storage: StorageUsage(
        game: 58_200_000_000, mods: 2_350_000_000, shaders: 1_100_000_000, downloads: 262_000_000, support: 3_400_000_000),
      hasPreviousEngine: true, isTidying: name == "tidying")
    model.updates.setSample(
      name == "app-update" ? .available(version: "0.3.0", page: ProjectLink.source) : .current)
    let hasGame = facts.gameInstalled
    let folder = URL(fileURLWithPath: root).appending(path: "mods")
    let mods: [(String, Int64, Bool, Bool, Bool)] = [
      ("agent_y35_police", 148_000_000, true, true, false),
      ("coastal_highway_map", 1_320_000_000, true, false, false),
      ("etk_drift_pack", 512_000_000, false, false, false),
      ("pickup_offroad_parts", 370_000_000, true, false, true),
    ]
    model.mods.setSample(
      folder: hasGame && name != "no-mods-folder" ? folder : nil,
      mods: hasGame ? mods.map { name, size, isOn, isFromGame, isDamaged in
        Mod(
          url: folder.appending(path: name + ".zip"), size: size, modified: .now, isOn: isOn, isFromGame: isFromGame,
          isDamaged: isDamaged)
      } : [])
    if hasGame {
      model.controllers.setSample([
        ControllerInfo(
          id: ObjectIdentifier(model), name: "DualSense", category: "DualSense", battery: 0.8, charging: false,
          hasLight: true)
      ])
    }
    return model
  }

  // MARK: Pictures

  private static func takeAll(into directory: URL) async {
    for (name, look) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
      NSApp.appearance = NSAppearance(named: look)
      for (state, facts) in states {
        let navigation = Navigation()
        navigation.isExpanded = false
        await shoot(root(model(facts, name: state), navigation), nil, "small/\(state)-\(name)", directory)
        guard !Stage(facts).isSetup, facts.gameInstalled else { continue }
        for place in Place.allCases where place == .drive || state == "ready" {
          let navigation = Navigation()
          navigation.show(place)
          let file = place == .drive ? state : place.rawValue
          await shoot(
            root(model(facts, name: state), navigation), NSSize(width: 940, height: 680), "full/\(file)-\(name)", directory)
        }
      }
      let ready = states.first { $0.0 == "ready" }!.1
      let empty = model(ready, name: "no-mods-folder")
      empty.controllers.setSample([])
      for place in [Place.mods, .controllers] {
        let navigation = Navigation()
        navigation.show(place)
        await shoot(root(empty, navigation), NSSize(width: 940, height: 680), "full/\(place.rawValue)-empty-\(name)", directory)
      }
      for page in SettingsPage.allCases {
        let navigation = Navigation()
        navigation.settingsPage = page
        let height: CGFloat = page == .about || page == .advanced ? 1000 : 700
        let view = SettingsView().environment(model(ready, name: "ready")).environment(navigation)
        await shoot(view, NSSize(width: 800, height: height), "settings/\(page.rawValue)-\(name)", directory)
      }
      let dx12 = states.first { $0.0 == "dx12-ready" }!.1
      let navigation = Navigation()
      navigation.settingsPage = .advanced
      await shoot(
        SettingsView().environment(model(dx12, name: "dx12-ready")).environment(navigation), NSSize(width: 800, height: 1000),
        "settings/advanced-dx12-\(name)", directory)
      let notes = """
        Smoother starts and a tidier mod list.

        **Driving**
        - The game starts about as fast as Steam lets it.
        - The controller keeps its light color after a restart.

        **Mods**
        - Sort by size or by date.
        """
      let offer = UpdateService.Offer(version: "0.3.0", notes: notes, size: 5_100_000, page: ProjectLink.releases)
      let steps: [(String, UpdateService.Step)] = [
        ("found", .found), ("downloading", .downloading(received: 2_300_000, total: 5_100_000)), ("current", .current),
        ("failed", .failed(text("The Internet connection appears to be offline.", "Es besteht anscheinend keine Verbindung zum Internet."))),
      ]
      for (file, step) in steps {
        let service = UpdateService()
        service.setSample(step: step, offer: offer)
        await shoot(UpdateView().environment(service), nil, "update/update-\(file)-\(name)", directory)
      }
      await shoot(alert: Questions.moveToApplications, "dialogs/applications-\(name)", directory)
      await shoot(alert: Questions.quitGame, "dialogs/quit-game-\(name)", directory)
      await shoot(alert: Questions.uninstall, "dialogs/uninstall-\(name)", directory)
      await shoot(alert: Questions.move(to: "/Volumes/Games/BeamMac"), "dialogs/move-\(name)", directory)
    }
  }

  private static func root(_ model: AppModel, _ navigation: Navigation) -> some View {
    RootView().environment(model).environment(navigation)
  }

  private static func shoot(_ view: some View, _ size: NSSize?, _ name: String, _ directory: URL) async {
    guard isWanted(name) else { return }
    let window = ShotWindow(
      contentRect: NSRect(origin: .zero, size: size ?? NSSize(width: 480, height: 400)),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered,
      defer: false)
    let host = NSHostingController(rootView: view.environment(\.controlActiveState, .key))
    host.sceneBridgingOptions = [.title, .toolbars]
    window.contentViewController = host
    window.toolbarStyle = .unified
    if let size { window.setContentSize(size) }
    window.center()
    await capture(window, name, directory)
    window.contentViewController = nil
  }

  private static func shoot(alert question: Question, _ name: String, _ directory: URL) async {
    guard isWanted(name) else { return }
    let alert = question.alert
    alert.layout()
    // An alert's own window stays empty until runModal, so its content moves.
    guard let content = alert.window.contentView else { return }
    let window = ShotWindow(
      contentRect: NSRect(origin: .zero, size: content.frame.size), styleMask: [.titled, .fullSizeContentView],
      backing: .buffered, defer: false)
    window.titlebarAppearsTransparent = true
    window.contentView = content
    window.center()
    await capture(window, name, directory)
  }

  private static func isWanted(_ name: String) -> Bool {
    guard let only = value(after: "--only")?.components(separatedBy: ",") else { return true }
    return only.contains { name.hasSuffix($0) }
  }

  /// Photographs one window by its number, behind everything else, so neither
  /// the user nor another window gets into the picture.
  private static func capture(_ window: NSWindow, _ name: String, _ directory: URL) async {
    window.isReleasedWhenClosed = false
    window.ignoresMouseEvents = true
    window.orderBack(nil)
    try? await Task.sleep(for: .milliseconds(900))
    let variant = value(after: "--variant").map { "-" + $0 } ?? ""
    let file = directory.appending(path: name + variant + ".png")
    try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? FileManager.default.removeItem(at: file)
    // The window server sometimes has no image yet, so a second try follows.
    for _ in 0..<3 {
      let process = Process()
      process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
      process.arguments = ["-x", "-o", "-l", String(window.windowNumber), file.path]
      try? process.run()
      while process.isRunning { try? await Task.sleep(for: .milliseconds(30)) }
      if process.terminationStatus == 0 { break }
      try? await Task.sleep(for: .milliseconds(500))
    }
    print(FileManager.default.fileExists(atPath: file.path) ? "ok" : "FAILED", name)
    window.orderOut(nil)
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
#endif
