import SwiftUI

struct RootView: View {
  @Environment(AppModel.self) private var model
  @Environment(Navigation.self) private var navigation

  /// Setup and everything that stops the game from being there belong to the
  /// small view; there is nothing to manage yet.
  private var isExpanded: Bool { navigation.isExpanded && !model.stage.isSetup && model.isLoaded }

  var body: some View {
    Group {
      if model.home == nil {
        ContentUnavailableView {
          Label("BeamMac is incomplete", systemImage: "exclamationmark.triangle")
        } description: {
          Text("Files are missing inside the app. Download BeamMac again and drag it into Applications.")
        }
        .frame(width: 480, height: 320)
      } else if !model.isLoaded {
        ProgressView().controlSize(.small).frame(width: 480, height: 320)
      } else if isExpanded {
        WorkspaceView()
      } else {
        CompactView()
      }
    }
    .background(WindowFitter(isExpanded: isExpanded))
    // A mod can be dropped anywhere; the folder exists after the first drive.
    .dropDestination(for: URL.self) { urls, _ in
      let archives = urls.filter { $0.pathExtension.lowercased() == "zip" }
      guard let home = model.home, model.mods.folder != nil, !archives.isEmpty else { return false }
      Task {
        await model.mods.add(archives, home: home)
        navigation.show(.mods)
      }
      return true
    }
    // Mods often arrive through Finder or the game itself.
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      Task { await model.reloadMods() }
    }
  }
}

/// Switches between the small and the full view, next to the settings.
struct WindowToolbar: ToolbarContent {
  @Environment(AppModel.self) private var model
  @Environment(Navigation.self) private var navigation

  var body: some ToolbarContent {
    if !model.stage.isSetup {
      ToolbarItem(placement: .primaryAction) {
        Button { navigation.isExpanded.toggle() } label: {
          if navigation.isExpanded {
            Label("Small Window", systemImage: "arrow.down.right.and.arrow.up.left")
          } else {
            Label("Full Window", systemImage: "arrow.up.left.and.arrow.down.right")
          }
        }
        .labelStyle(.titleAndIcon)
        .help(navigation.isExpanded ? Text("Back to the small window (⇧⌘M)") : Text("Mods, controllers and more (⇧⌘M)"))
      }
    }
    ToolbarItem(placement: .primaryAction) {
      SettingsLink { Label("Settings", systemImage: "gearshape") }
        .help(Text("Settings (⌘,)"))
    }
  }
}
