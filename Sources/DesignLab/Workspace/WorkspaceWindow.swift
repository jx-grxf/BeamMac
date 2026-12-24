import SwiftUI

enum Place: String, CaseIterable, Identifiable {
  case drive, mods, controllers

  var id: String { rawValue }

  var title: LocalizedStringResource {
    switch self {
    case .drive: "Drive"
    case .mods: "Mods"
    case .controllers: "Controllers"
    }
  }

  var symbol: String {
    switch self {
    case .drive: "steeringwheel"
    case .mods: "shippingbox"
    case .controllers: "gamecontroller"
    }
  }
}

/// Direction B: a full window with places in the sidebar. The bar with the
/// button floats at the bottom of every one, like the player in Music.
struct WorkspaceWindow: View {
  @Environment(LabModel.self) private var model
  @State var place: Place = .drive

  var body: some View {
    if model.stage.isSetup {
      SetupGuide()
        .frame(minWidth: 820, minHeight: 560)
        .bottomBar { DriveBar() }
        .navigationTitle(Text(verbatim: "BeamMac"))
        .toolbarBackground(.hidden, for: .windowToolbar)
    } else {
      NavigationSplitView {
        List(Place.allCases, selection: selection) { place in
          Label { Text(place.title) } icon: { Image(systemName: place.symbol) }
            .badge(place == .mods ? model.mods.count : 0)
            .tag(place)
        }
        .navigationSplitViewColumnWidth(200)
        .toolbar(removing: .sidebarToggle)
      } detail: {
        detail
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .bottomBar { DriveBar() }
          .navigationTitle(Text(place.title))
          .toolbar { WorkspaceToolbar() }
      }
      .frame(minWidth: 820, minHeight: 560)
    }
  }

  @ViewBuilder
  private var detail: some View {
    switch place {
    case .drive: DrivePlace()
    case .mods: ModsPlace()
    case .controllers: ControllersPlace()
    }
  }

  private var selection: Binding<Place?> {
    Binding(get: { place }, set: { if let new = $0 { place = new } })
  }
}

private struct WorkspaceToolbar: ToolbarContent {
  @Environment(\.showSettings) private var showSettings

  var body: some ToolbarContent {
    ToolbarItem(placement: .primaryAction) {
      Button { showSettings?() } label: { Label("Settings", systemImage: "gearshape") }
    }
  }
}

struct DriveBar: View {
  @Environment(LabModel.self) private var model

  var body: some View {
    let situation = model.situation
    HStack(spacing: Theme.s3) {
      AppIcon(size: 46)
      VStack(alignment: .leading, spacing: 3) {
        HStack(alignment: .firstTextBaseline, spacing: Theme.s2) {
          Text(headline(situation)).font(.headline)
          if isMeasured(situation) {
            Text(situation.detail)
              .font(.callout)
              .foregroundStyle(.secondary)
              .monospacedDigit()
          }
        }
        if case .working(let fraction?) = situation.turn {
          ShiftProgress(fraction: fraction).frame(maxWidth: 420)
        }
        if !isMeasured(situation) {
          Text(situation.detail)
            .font(.callout)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
      }
      .lineLimit(1)
      Spacer(minLength: Theme.s3)
      if model.stage == .launchFailed { CopyReportButton().controlSize(.large) }
      control(situation)
    }
    .padding(.leading, Theme.s4)
    .padding(.trailing, Theme.s3)
    .frame(height: 72)
    .frame(maxWidth: 760)
    .floatingSurface(cornerRadius: 36)
    .padding(.horizontal, Theme.s5)
    .padding(.bottom, Theme.s4)
    .padding(.top, Theme.s2)
  }

  private func isMeasured(_ situation: Situation) -> Bool {
    if case .working(.some) = situation.turn { return true }
    return false
  }

  /// The button carries the verb, so the line next to it names the state.
  private func headline(_ situation: Situation) -> LocalizedStringResource {
    switch model.stage {
    case .welcome: "Not set up yet"
    case .lowSpace: "Setup can’t start yet"
    case .steamLogin: "Waiting for your Steam login"
    case .gameMissing: "Steam is ready"
    case .downloadStopped: "Setup stopped"
    case .ready: "Ready to drive"
    case .launchFailed: "Steam needs a restart"
    case .installing, .downloading, .starting, .running: situation.title
    }
  }

  @ViewBuilder
  private func control(_ situation: Situation) -> some View {
    switch situation.turn {
    case .yourTurn:
      Button { model.pressMainButton() } label: {
        Label { Text(situation.verb) } icon: { Image(systemName: situation.symbol) }
      }
      .buttonStyle(BarButtonStyle())
      .keyboardShortcut(.defaultAction)
    case .working(let fraction):
      if let fraction {
        Text(fraction, format: .percent.precision(.fractionLength(0)))
          .font(.title3.weight(.medium))
          .monospacedDigit()
          .padding(.trailing, Theme.s3)
      } else {
        ProgressView().controlSize(.small).padding(.trailing, Theme.s4)
      }
    case .running:
      QuitGameButton().controlSize(.extraLarge)
    }
  }
}

private struct BarButtonStyle: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var hovering = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.title3.weight(.semibold))
      .foregroundStyle(.white)
      .padding(.horizontal, Theme.s5)
      .frame(minWidth: 132, minHeight: 48)
      // Solid: the bar is glass already, and glass on glass loses its edge.
      .background(Theme.knob, in: .capsule)
      .brightness(hovering ? 0.03 : 0)
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
      .animation(Theme.hover, value: configuration.isPressed)
      .animation(Theme.hover, value: hovering)
      .onHover { hovering = $0 }
  }
}

struct WorkspaceSettings: View {
  @State var page: SettingsPage

  var body: some View {
    NavigationSplitView {
      List(SettingsPage.allCases, selection: selection) { page in
        Label { Text(page.title) } icon: { Image(systemName: page.symbol) }.tag(page)
      }
      .navigationSplitViewColumnWidth(200)
      .toolbar(removing: .sidebarToggle)
    } detail: {
      page.content.navigationTitle(Text(page.title))
    }
    .frame(minWidth: 760, minHeight: 560)
  }

  private var selection: Binding<SettingsPage?> {
    Binding(get: { page }, set: { if let new = $0 { page = new } })
  }
}
