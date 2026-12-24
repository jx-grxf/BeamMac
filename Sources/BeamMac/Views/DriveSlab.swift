import SwiftUI

/// The one button of the small window. The red knob means a click is expected.
/// While BeamMac works, the knob moves through the slot at the bottom.
struct DriveSlab: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    let situation = model.situation
    switch situation.turn {
    case .yourTurn(let action):
      Button { model.perform(action) } label: {
        SlabLabel(situation: situation) {
          Knob(symbol: situation.symbol, size: 52)
        } trailing: {
          EmptyView()
        }
        .contentShape(.rect(cornerRadius: Theme.slabRadius, style: .continuous))
      }
      .buttonStyle(SlabButtonStyle())
      .keyboardShortcut(.defaultAction)
    case .working(let fraction):
      WorkingSlab(situation: situation, fraction: fraction)
    case .running:
      SlabLabel(situation: situation) {
        Image(systemName: "steeringwheel")
          .font(.system(size: 30))
          .foregroundStyle(.secondary)
          .frame(width: 52)
          .accessibilityHidden(true)
      } trailing: {
        Button("Quit Game…") { model.quitGame() }.controlSize(.large)
      }
      .background(Theme.boxFill, in: .rect(cornerRadius: Theme.slabRadius, style: .continuous))
    }
  }
}

private struct SlabLabel<Leading: View, Trailing: View>: View {
  let situation: Situation
  @ViewBuilder var leading: Leading
  @ViewBuilder var trailing: Trailing

  var body: some View {
    HStack(spacing: Theme.s4) {
      leading
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: Theme.s2) {
          Text(situation.title)
            .font(.title2.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
          GraphicsBadge()
        }
        Text(situation.detail)
          .monospacedDigit()
          .foregroundStyle(.secondary)
          .lineLimit(2)
      }
      .accessibilityElement(children: .combine)
      Spacer(minLength: Theme.s2)
      trailing
    }
    .padding(.horizontal, Theme.s4)
    .frame(height: 84)
    .frame(maxWidth: .infinity)
  }
}

private struct WorkingSlab: View {
  let situation: Situation
  let fraction: Double?

  var body: some View {
    VStack(alignment: .leading, spacing: Theme.s2) {
      HStack(alignment: .firstTextBaseline) {
        Text(situation.title).font(.title3.weight(.semibold))
        GraphicsBadge()
        Spacer(minLength: Theme.s2)
        if let fraction {
          Text(fraction, format: .percent.precision(.fractionLength(0)))
            .font(.title3.weight(.medium))
            .monospacedDigit()
        } else {
          ProgressView().controlSize(.small)
        }
      }
      if let fraction { ShiftProgress(fraction: fraction) }
      HStack(alignment: .firstTextBaseline) {
        Text(situation.detail)
          .foregroundStyle(.secondary)
          .monospacedDigit()
        Spacer(minLength: Theme.s2)
        WorkingAction().buttonStyle(.link)
      }
      .font(.callout)
    }
    .lineLimit(1)
    .padding(.horizontal, Theme.s4)
    .padding(.vertical, Theme.s3)
    .frame(minHeight: 84)
    .background(Theme.boxFill, in: .rect(cornerRadius: Theme.slabRadius, style: .continuous))
  }
}

/// What can be done while the main button is busy.
struct WorkingAction: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    switch model.stage {
    case .installing, .starting, .moving, .steamBusy:
      if model.activity != nil { Button("Cancel") { model.cancel() } }
    case .downloading, .updatingGame:
      // Pausing a download is up to Steam.
      Button("Show Steam") { Task { await model.openSteam() } }
        .disabled(model.activity != nil)
    default: EmptyView()
    }
  }
}

private struct SlabButtonStyle: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var hovering = false

  func makeBody(configuration: Configuration) -> some View {
    let shape = RoundedRectangle(cornerRadius: Theme.slabRadius, style: .continuous)
    configuration.label
      .background(.primary.opacity(hovering ? 0.10 : 0.06), in: shape)
      .floatingSurface(interactive: true, cornerRadius: Theme.slabRadius)
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
      .animation(Theme.hover, value: configuration.isPressed)
      .animation(Theme.hover, value: hovering)
      .onHover { hovering = $0 }
  }
}
