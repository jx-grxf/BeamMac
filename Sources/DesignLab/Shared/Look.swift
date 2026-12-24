import Foundation

/// The three presets of the app, described by what the driver sees. The values
/// match GameSettings.apply(_:launch:).
enum Look: String, CaseIterable, Identifiable {
  case smooth, balanced, beautiful

  var id: String { rawValue }

  var title: LocalizedStringResource {
    switch self {
    case .smooth: "Smooth"
    case .balanced: "Balanced"
    case .beautiful: "Beautiful"
    }
  }

  var summary: LocalizedStringResource {
    switch self {
    case .smooth: "Simple graphics, no mirrors, no traffic."
    case .balanced: "Normal graphics with soft shadows, no mirrors."
    case .beautiful: "High graphics with mirrors, reflections and traffic."
    }
  }

  var frameLimit: Int {
    switch self {
    case .smooth, .beautiful: 60
    case .balanced: 40
    }
  }

  /// An estimate from the chip class, in words. Measured numbers would need
  /// drives on that Mac, so none are shown.
  var estimate: LocalizedStringResource {
    switch self {
    case .smooth: "Should run evenly almost everywhere"
    case .balanced: "Should run evenly on most maps"
    case .beautiful: "Will probably slow down in towns and traffic"
    }
  }

  var graphics: LocalizedStringResource {
    switch self {
    case .smooth: "Simple"
    case .balanced: "Normal"
    case .beautiful: "High"
    }
  }

  var hasMirrors: Bool { self == .beautiful }
  var hasReflections: Bool { self == .beautiful }

  var traffic: LocalizedStringResource {
    self == .beautiful ? "5 cars" : "None"
  }
}
