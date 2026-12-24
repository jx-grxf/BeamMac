import SwiftUI

/// The shift knob from the icon with the symbol of the next step.
struct Knob: View {
  let symbol: String
  var size: CGFloat = 48

  var body: some View {
    Image(systemName: symbol)
      .font(.system(size: size * 0.4, weight: .semibold))
      .foregroundStyle(.white)
      .frame(width: size, height: size)
      // Glass would drop the red in inactive windows, and it has to stay visible
      // while Steam is in front.
      .background(Theme.knob, in: .circle)
      .accessibilityHidden(true)
  }
}

/// Progress as a shift gate: the knob moves through the slot until it is your turn.
/// It sits inside the slot; a knob on a thin track would look like a slider.
struct ShiftProgress: View {
  let fraction: Double
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private static let height: CGFloat = 16
  private static let inset: CGFloat = 2

  var body: some View {
    GeometryReader { proxy in
      let travel = max(0, proxy.size.width - Self.height) * min(max(fraction, 0), 1)
      ZStack(alignment: .leading) {
        Capsule().fill(.primary.opacity(0.12))
        Capsule().fill(.primary.opacity(0.28)).frame(width: travel + Self.height)
        Circle().fill(Theme.knob)
          .padding(Self.inset)
          .frame(width: Self.height)
          .offset(x: travel)
      }
      .animation(reduceMotion ? nil : Theme.expand, value: fraction)
    }
    .frame(height: Self.height)
    .accessibilityRepresentation { ProgressView(value: fraction) }
  }
}

struct AppIcon: View {
  var size: CGFloat
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    // The system's icon follows the Dock's setting, not this window.
    if let image = NSImage(named: colorScheme == .dark ? "IconDark" : "IconLight") {
      Image(nsImage: image)
        .resizable()
        .interpolation(.high)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
  }
}
