import AppKit
import Observation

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

/// Which view the window shows. There is one window for both, so the small and
/// the full view can never disagree or be open at the same time.
@MainActor
@Observable
final class Navigation {
  var isExpanded: Bool
  var place: Place = .drive
  var settingsPage: SettingsPage = .general

  var startsExpanded = UserDefaults.standard.bool(forKey: "startsExpanded") {
    didSet { UserDefaults.standard.set(startsExpanded, forKey: "startsExpanded") }
  }

  var appearance = Appearance.stored {
    didSet {
      UserDefaults.standard.set(appearance.rawValue, forKey: "appearance")
      appearance.apply()
    }
  }

  init() { isExpanded = UserDefaults.standard.bool(forKey: "startsExpanded") }

  func show(_ place: Place) {
    self.place = place
    isExpanded = true
  }
}

/// Light, dark or whatever the Mac uses. Set on the app, so alerts, panels and
/// menus follow along with the windows.
enum Appearance: String, CaseIterable, Identifiable {
  case system, light, dark

  var id: String { rawValue }

  var title: LocalizedStringResource {
    switch self {
    case .system: "System"
    case .light: "Light"
    case .dark: "Dark"
    }
  }

  static var stored: Appearance {
    UserDefaults.standard.string(forKey: "appearance").flatMap(Appearance.init(rawValue:)) ?? .system
  }

  @MainActor
  func apply() {
    NSApp.appearance =
      switch self {
      case .system: nil
      case .light: NSAppearance(named: .aqua)
      case .dark: NSAppearance(named: .darkAqua)
      }
  }
}

/// Languages carry their own names, so everybody finds theirs.
enum AppLanguage: String, CaseIterable, Identifiable {
  case system, en, de

  var id: String { rawValue }

  private static let key = "AppleLanguages"

  /// Read from BeamMac's own defaults; the global ones always hold a list too.
  static var current: AppLanguage {
    get {
      let domain = Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0) }
      return (domain?[key] as? [String])?.first.flatMap(AppLanguage.init(rawValue:)) ?? .system
    }
    set {
      if newValue == .system {
        UserDefaults.standard.removeObject(forKey: key)
      } else {
        UserDefaults.standard.set([newValue.rawValue], forKey: key)
      }
    }
  }
}
