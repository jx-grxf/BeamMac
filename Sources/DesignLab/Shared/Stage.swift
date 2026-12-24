import Foundation

enum Stage: String, CaseIterable, Identifiable {
  case welcome
  case lowSpace
  case installing
  case steamLogin
  case gameMissing
  case downloading
  case downloadStopped
  case ready
  case starting
  case running
  case launchFailed

  var id: String { rawValue }

  /// The game is not on this Mac yet, so there is nothing to choose or adjust.
  var isSetup: Bool {
    switch self {
    case .welcome, .lowSpace, .installing, .steamLogin, .gameMissing, .downloading, .downloadStopped: true
    case .ready, .starting, .running, .launchFailed: false
    }
  }

  /// Where a click on the main button leads in the lab.
  var next: Stage {
    switch self {
    case .lowSpace: .welcome
    case .welcome, .downloadStopped: .installing
    case .installing: .steamLogin
    case .steamLogin: .gameMissing
    case .gameMissing: .downloading
    case .downloading: .ready
    case .ready, .launchFailed: .starting
    case .starting: .running
    case .running: .ready
    }
  }
}

/// What the main button shows. `yourTurn` means a click is expected; the button
/// carries the red knob then and only then. While BeamMac works, the knob moves
/// through its slot.
struct Situation {
  enum Turn: Equatable {
    case yourTurn
    case working(Double?)
    case running
  }

  var turn: Turn
  var title: LocalizedStringResource
  var detail: LocalizedStringResource
  var symbol: String
  /// A shorter verb for places where title and button stand side by side.
  var verb: LocalizedStringResource
}

/// Something the reader has to know before the button makes sense.
struct Notice {
  var isProblem: Bool
  var title: LocalizedStringResource
  var text: LocalizedStringResource
}

enum SetupStep: Int, CaseIterable, Identifiable {
  case install, login, game

  var id: Int { rawValue }

  var title: LocalizedStringResource {
    switch self {
    case .install: "Install Windows support"
    case .login: "Log in to Steam"
    case .game: "Download BeamNG.drive"
    }
  }

  var caption: LocalizedStringResource {
    switch self {
    case .install: "Steam and what it needs to run on a Mac. About 265 MB."
    case .login: "With your own account. Your password goes to Steam, not to BeamMac."
    case .game: "About 55 GB, through Steam. You need to own the game there."
    }
  }

  enum Progress { case done, current, failed, waiting }

  func progress(in stage: Stage) -> Progress {
    let current: SetupStep
    switch stage {
    case .welcome, .lowSpace: return .waiting
    case .installing: current = .install
    case .downloadStopped: return self == .install ? .failed : .waiting
    case .steamLogin: current = .login
    case .gameMissing, .downloading: current = .game
    default: return .done
    }
    if rawValue < current.rawValue { return .done }
    return self == current ? .current : .waiting
  }
}
