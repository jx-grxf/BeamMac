import SwiftUI

/// The full view: places in the sidebar, and the bar with the button floating
/// at the bottom of every one, like the player in Music.
struct WorkspaceView: View {
  @Environment(AppModel.self) private var model
  @Environment(Navigation.self) private var navigation

  var body: some View {
    NavigationSplitView {
      List(Place.allCases, selection: selection) { place in
        Label { Text(place.title) } icon: { Image(systemName: place.symbol) }
          .badge(place == .mods ? model.mods.mods.count : 0)
          .tag(place)
      }
      .navigationSplitViewColumnWidth(200)
      .toolbar(removing: .sidebarToggle)
    } detail: {
      detail
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .bottomBar { DriveBar() }
        .navigationTitle(Text(navigation.place.title))
        .toolbar { WindowToolbar() }
    }
    .frame(minWidth: 820, maxWidth: .infinity, minHeight: 560, maxHeight: .infinity)
  }

  @ViewBuilder
  private var detail: some View {
    switch navigation.place {
    case .drive: DrivePlace()
    case .mods: ModsPlace()
    case .controllers: ControllersPlace()
    }
  }

  /// List selection is optional; an empty click keeps the current place.
  private var selection: Binding<Place?> {
    Binding(get: { navigation.place }, set: { if let new = $0 { navigation.place = new } })
  }
}

struct DriveBar: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    let situation = model.situation
    HStack(spacing: Theme.s3) {
      AppIcon(size: 46)
      VStack(alignment: .leading, spacing: 3) {
        HStack(alignment: .firstTextBaseline, spacing: Theme.s2) {
          Text(situation.headline).font(.headline)
          GraphicsBadge()
          if fraction != nil { detail(situation) }
        }
        if let fraction {
          ShiftProgress(fraction: fraction).frame(maxWidth: 420)
        } else {
          detail(situation)
        }
      }
      .lineLimit(1)
      Spacer(minLength: Theme.s3)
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

  private var fraction: Double? {
    if case .working(let value) = model.situation.turn { value } else { nil }
  }

  private func detail(_ situation: Situation) -> some View {
    Text(situation.detail)
      .font(.callout)
      .foregroundStyle(.secondary)
      .monospacedDigit()
  }

  @ViewBuilder
  private func control(_ situation: Situation) -> some View {
    switch situation.turn {
    case .yourTurn(let action):
      Button { model.perform(action) } label: {
        Label { Text(situation.verb) } icon: { Image(systemName: situation.symbol) }
      }
      .buttonStyle(BarButtonStyle())
      .keyboardShortcut(.defaultAction)
    case .working(let fraction):
      WorkingAction().controlSize(.large)
      Group {
        if let fraction {
          Text(fraction, format: .percent.precision(.fractionLength(0)))
            .font(.title3.weight(.medium))
            .monospacedDigit()
        } else {
          ProgressView().controlSize(.small)
        }
      }
      .padding(.horizontal, Theme.s2)
    case .running:
      Button("Quit Game…") { model.quitGame() }.controlSize(.extraLarge)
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
      .lineLimit(1)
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
