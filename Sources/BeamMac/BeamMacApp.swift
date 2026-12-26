import AppKit
import SwiftUI

@main
enum Main {
  static func main() {
    #if DEBUG
      if Shots.isRequested { return Shots.run() }
    #endif
    BeamMacApp.main()
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  weak var model: AppModel?

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    model?.mayQuit() == false ? .terminateCancel : .terminateNow
  }

  // Before the first window, which would otherwise flash in the other look.
  func applicationWillFinishLaunching(_ notification: Notification) { Appearance.stored.apply() }
}

struct BeamMacApp: App {
  @NSApplicationDelegateAdaptor private var delegate: AppDelegate
  @State private var model = AppModel()
  @State private var navigation = Navigation()
  @AppStorage("showsMenuBar") private var showsMenuBar = false

  var body: some Scene {
    Window("BeamMac", id: "main") {
      RootView()
        .environment(model)
        .environment(navigation)
        .task {
          delegate.model = model
          if await AppMover.offer() { return }
          model.startPolling()
        }
    }
    .windowResizability(.contentSize)
    .windowToolbarStyle(.unified)
    .commands { BeamMacCommands(model: model, navigation: navigation) }

    Window("Log", id: "log") {
      LogView().environment(model)
    }
    .defaultSize(width: 700, height: 420)

    Settings {
      SettingsView()
        .environment(model)
        .environment(navigation)
    }
    .windowResizability(.contentMinSize)

    MenuBarExtra("BeamMac", systemImage: "steeringwheel", isInserted: $showsMenuBar) {
      MenuBarMenu().environment(model)
    }
  }
}

struct BeamMacCommands: Commands {
  let model: AppModel
  let navigation: Navigation

  var body: some Commands {
    CommandGroup(replacing: .newItem) {}
    CommandGroup(replacing: .appInfo) { AboutButton(navigation: navigation) }
    CommandGroup(after: .appInfo) {
      Button("Check for Updates…") { model.updates.act() }
    }
    CommandGroup(before: .windowSize) {
      Button(navigation.isExpanded ? "Small Window" : "Full Window") { navigation.isExpanded.toggle() }
        .keyboardShortcut("m", modifiers: [.command, .shift])
        .disabled(model.stage.isSetup)
      ForEach(Array(Place.allCases.enumerated()), id: \.element) { index, place in
        Button { navigation.show(place) } label: { Text(place.title) }
          .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
          .disabled(model.stage.isSetup)
      }
      Divider()
    }
    CommandMenu("Game") {
      Button("Drive") { Task { await model.drive() } }
        .keyboardShortcut("d")
        .disabled(model.stage != .ready)
      Toggle("Play Online with BeamMP", isOn: Bindable(model).multiplayer)
      Button("Quit Game…") { model.quitGame() }
        .disabled(model.stage != .running)
      Divider()
      Button("Open Steam") { Task { await model.openSteam() } }
        .keyboardShortcut("s", modifiers: [.command, .shift])
        .disabled(!model.isSetUp || model.activity != nil)
      Button("Reload Mods") { Task { await model.reloadMods() } }
        .keyboardShortcut("r")
        .disabled(model.mods.folder == nil && !model.gameInstalled)
    }
    CommandGroup(replacing: .help) {
      Link("BeamMac Help", destination: ProjectLink.help)
    }
  }
}

private struct AboutButton: View {
  let navigation: Navigation
  @Environment(\.openSettings) private var openSettings

  var body: some View {
    Button("About BeamMac") {
      navigation.settingsPage = .about
      openSettings()
    }
  }
}

enum ProjectLink {
  static let website = URL(string: "https://johannesgrof.me/projects/beammac")!
  static let help = URL(string: "https://github.com/jx-grxf/BeamMac/issues")!
  static let source = URL(string: "https://github.com/jx-grxf/BeamMac")!
  static let releases = URL(string: "https://github.com/jx-grxf/BeamMac/releases/latest")!
  static let steamAccount = URL(string: "https://store.steampowered.com/join/")!
  static let store = URL(string: "https://store.steampowered.com/app/284160/")!
}
