import SwiftUI

enum Theme {
  static let s1: CGFloat = 4
  static let s2: CGFloat = 8
  static let s3: CGFloat = 12
  static let s4: CGFloat = 16
  static let s5: CGFloat = 20
  static let s6: CGFloat = 28

  static let slabRadius: CGFloat = 22
  static let boxRadius: CGFloat = 14

  // The red of the shift knob in the icon. It means "your turn" and appears once
  // per window; everything else stays neutral. White on it has 4.6:1. Problems
  // are orange, so the two never mix.
  static let knob = Color(red: 0.86, green: 0.20, blue: 0.18)

  static let boxFill = AnyShapeStyle(.primary.opacity(0.045))
  static let hoverFill = AnyShapeStyle(.primary.opacity(0.06))

  static let hover = Animation.snappy(duration: 0.16)
  static let expand = Animation.snappy(duration: 0.22)

  #if DEBUG
    /// Draws the macOS 14 and 15 version on a newer system, to look at both.
    static let forcesClassic = CommandLine.arguments.contains("--classic")
  #else
    static let forcesClassic = false
  #endif
}

extension View {
  /// A control that floats above content: Liquid Glass from macOS 26,
  /// the bar material with a hairline before that.
  @ViewBuilder
  func floatingSurface(interactive: Bool = false, cornerRadius: CGFloat) -> some View {
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    if #available(macOS 26.0, *), !Theme.forcesClassic {
      glassEffect(.regular.interactive(interactive), in: shape)
    } else {
      background(.regularMaterial, in: shape)
        .overlay(shape.strokeBorder(.primary.opacity(0.10), lineWidth: 1))
        .shadow(color: .black.opacity(0.10), radius: 8, y: 2)
    }
  }

  /// Secondary buttons next to the main one.
  @ViewBuilder
  func quietButton() -> some View {
    if #available(macOS 26.0, *), !Theme.forcesClassic {
      buttonStyle(.glass)
    } else {
      buttonStyle(.bordered)
    }
  }

  /// Keeps a bar at the bottom edge; content scrolls under it.
  @ViewBuilder
  func bottomBar(@ViewBuilder content: () -> some View) -> some View {
    if #available(macOS 26.0, *), !Theme.forcesClassic {
      safeAreaBar(edge: .bottom, spacing: 0, content: content)
    } else {
      safeAreaInset(edge: .bottom, spacing: 0, content: content)
    }
  }
}

/// Plain rounded area behind groups of rows. Content stays opaque, glass is for controls.
struct Box<Content: View>: View {
  @ViewBuilder var content: Content

  var body: some View {
    VStack(spacing: 0) { content }
      .background(Theme.boxFill, in: .rect(cornerRadius: Theme.boxRadius, style: .continuous))
  }
}
