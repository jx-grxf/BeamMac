import Foundation

/// What BeamMac itself is busy with.
enum Activity: Equatable, Sendable {
  case setup, installGame, openSteam, prepareSteam, launch, stop, uninstall, goBack
  case move(Double)
}

/// Everything the main button depends on, as plain values.
struct Facts: Equatable, Sendable {
  var steam = SteamStatus()
  var diskMissing = false
  var rosetta = true
  var isSetUp = true
  var gameInstalled = true
  var loggedIn = true
  var freeSpace: Int64?
  var transfer: GameTransfer?
  var activity: Activity?
  var progress: ScriptProgress?
  var status: ScriptMessage?
  var failure: ScriptMessage?
  /// What BeamMac was doing when `failure` came up.
  var failedActivity: Activity?
  var graphics = GraphicsAPI.dx11
}

enum Stage: Equatable, Sendable {
  case diskMissing
  case rosettaMissing
  case lowSpace
  case welcome
  case installing
  case steamLogin
  /// Steam starts or updates itself before the login or the game download.
  case steamBusy
  case gameMissing
  case downloading
  case ready
  case updatingGame
  case starting
  case steamQuestion
  case launcherOpen
  case running
  case stopping
  case moving
  case removing

  /// The game alone is about 55 GB; the rest covers Wine, Steam and updates.
  static let requiredSpace: Int64 = 70_000_000_000

  init(_ facts: Facts) {
    if facts.diskMissing { self = .diskMissing; return }
    switch facts.activity {
    case .move: self = .moving; return
    case .uninstall: self = .removing; return
    case .setup, .goBack: self = .installing; return
    case .stop: self = .stopping; return
    default: break
    }
    if facts.steam.state == .running { self = .running; return }
    if !facts.isSetUp {
      if !facts.rosetta { self = .rosettaMissing; return }
      self = (facts.freeSpace ?? .max) < Self.requiredSpace ? .lowSpace : .welcome
      return
    }
    switch facts.steam.state {
    case .login: self = .steamLogin; return
    case .question: self = .steamQuestion; return
    case .launcher: self = .launcherOpen; return
    case .stopping: self = .stopping; return
    default: break
    }
    if let transfer = facts.transfer {
      self = facts.gameInstalled && transfer.toDownload < 20_000_000_000 ? .updatingGame : .downloading
      return
    }
    if !facts.gameInstalled {
      let isWaiting = facts.activity == .openSteam || facts.activity == .installGame
      if isWaiting || facts.steam.state == .updating || facts.steam.state == .starting {
        self = .steamBusy
      } else {
        self = facts.loggedIn ? .gameMissing : .steamLogin
      }
      return
    }
    self = facts.activity == .launch || facts.steam.state == .launching ? .starting : .ready
  }

  /// There is no game to drive yet. The compact window then shows the steps.
  var isSetup: Bool {
    switch self {
    case .diskMissing, .rosettaMissing, .lowSpace, .welcome, .steamLogin, .steamBusy, .gameMissing, .downloading: true
    default: false
    }
  }

  /// A failure is old news once Steam or the game is past the point it broke at.
  var showsFailure: Bool {
    switch self {
    case .rosettaMissing, .lowSpace, .welcome, .steamLogin, .gameMissing, .ready: true
    default: false
    }
  }
}

enum MainAction: Equatable, Sendable {
  case lookAgain, installRosetta, chooseDisk, setUp, showSteam, openSteam, installGame, drive, driveWithDX11, resetGameSettings
}

/// What the main button shows. `yourTurn` means a click is expected; the button
/// carries the red knob then and only then. While BeamMac works, the knob moves
/// through its slot.
struct Situation {
  enum Turn: Equatable {
    case yourTurn(MainAction)
    case working(Double?)
    case running
  }

  var turn: Turn
  var title: LocalizedStringResource
  var detail: LocalizedStringResource
  var symbol: String
  /// A shorter verb for the bar, where the state stands next to the button.
  var verb: LocalizedStringResource
  /// The state for that bar.
  var headline: LocalizedStringResource

  init(
    _ turn: Turn, _ title: LocalizedStringResource, _ detail: LocalizedStringResource, symbol: String = "hourglass",
    verb: LocalizedStringResource? = nil, headline: LocalizedStringResource? = nil
  ) {
    self.turn = turn
    self.title = title
    self.detail = detail
    self.symbol = symbol
    self.verb = verb ?? title
    self.headline = headline ?? title
  }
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
    case .login: "With your Steam account, or a new one, which is free. Your password goes to Steam, not to BeamMac."
    case .game: "About 55 GB, through Steam. You need to have bought the game there."
    }
  }

  enum Progress { case done, current, failed, waiting }

  func progress(_ facts: Facts, stage: Stage) -> Progress {
    let current: SetupStep = !facts.isSetUp || stage == .installing ? .install : facts.loggedIn && stage != .steamLogin ? .game : .login
    if rawValue < current.rawValue { return .done }
    guard self == current else { return .waiting }
    if facts.failure != nil && stage.showsFailure { return .failed }
    return [.welcome, .lowSpace, .rosettaMissing, .diskMissing].contains(stage) ? .waiting : .current
  }
}

extension Situation {
  static func bytes(_ value: Int64) -> String { value.formatted(.byteCount(style: .file)) }

  init(_ facts: Facts, stage: Stage, profile: Profile, frameLimit: Int, multiplayer: Bool) {
    if stage.showsFailure, let failure = facts.failure, let retry = Problem(failure).retry(facts, stage: stage) {
      self = retry
      return
    }
    switch stage {
    case .diskMissing:
      self.init(.yourTurn(.lookAgain), "Look Again", "Connect the disk first", symbol: "arrow.clockwise", headline: "The disk is missing")
    case .rosettaMissing:
      self.init(
        .yourTurn(.installRosetta), "Install Rosetta", "Apple’s translator for Intel programs", symbol: "arrow.down",
        headline: "Rosetta is missing")
    case .lowSpace:
      self.init(
        .yourTurn(.chooseDisk), "Choose Another Disk", "Or free up space and come back", symbol: "externaldrive",
        verb: "Choose Disk", headline: "Not enough space")
    case .welcome:
      self.init(
        .yourTurn(.setUp), "Set Up BeamNG.drive", "Downloads about 265 MB, then opens Steam",
        symbol: "arrow.down", verb: "Set Up", headline: "Not set up yet")
    case .installing:
      self.init(.working(facts.progress?.fraction), "Installing Windows support", Self.setupDetail(facts))
    case .steamLogin:
      self.init(
        .yourTurn(facts.steam.state == .login ? .showSteam : .openSteam), "Log In to Steam", "In the Steam window",
        symbol: "macwindow", verb: "Show Steam", headline: "Waiting for your Steam login")
    case .steamBusy:
      self.init(.working(facts.steam.updateFraction), Self.steamTitle(facts), "Its window opens by itself")
    case .gameMissing:
      self.init(
        .yourTurn(.installGame), "Download BeamNG.drive", "Steam asks where to put it. The suggestion is fine.",
        symbol: "arrow.down", verb: "Download", headline: "Steam is ready")
    case .downloading, .updatingGame:
      let transfer = facts.transfer
      let title: LocalizedStringResource =
        transfer?.paused == true ? "The download is paused in Steam"
        : stage == .updatingGame ? "Updating BeamNG.drive" : "Downloading BeamNG.drive"
      self.init(.working(transfer?.fraction), title, Self.transferDetail(transfer))
    case .ready:
      let name = String(localized: profile.title)
      let detail: LocalizedStringResource =
        multiplayer ? "\(name), online with BeamMP" : frameLimit > 0 ? "\(name), up to \(frameLimit) fps" : "\(name)"
      self.init(.yourTurn(.drive), "Drive", detail, symbol: "play.fill", headline: "Ready to drive")
    case .starting:
      if facts.progress?.id == .dx12 {
        // Only the first time, and up to a few minutes long.
        self.init(
          .working(facts.progress?.percent.map { $0 / 100 }), "Downloading DirectX 12 support",
          "About 100 MB, then the game starts")
      } else {
        self.init(.working(nil), "Starting BeamNG.drive", Self.launchDetail(facts))
      }
    case .steamQuestion:
      self.init(
        .yourTurn(.showSteam), "Answer Steam’s Question", "BeamNG.drive starts afterwards", symbol: "macwindow",
        verb: "Show Steam", headline: "Steam has a question")
    case .launcherOpen:
      self.init(
        .yourTurn(.showSteam), "Show BeamNG’s Launcher", "Click Launch there", symbol: "macwindow", verb: "Show",
        headline: "BeamNG’s launcher is open")
    case .running:
      self.init(.running, "BeamNG.drive is running", "Changes here apply at the next start")
    case .stopping:
      let isSaving = facts.status?.status == .stopCloud
      self.init(.working(nil), "Closing Steam", isSaving ? "Steam is still saving to the cloud" : "This takes a moment")
    case .moving:
      var fraction: Double?
      if case .move(let value) = facts.activity { fraction = value }
      self.init(.working(fraction), "Moving your game", "Keep both disks connected")
    case .removing:
      self.init(.working(nil), "Removing the files", "This takes a moment")
    }
  }

  private static func setupDetail(_ facts: Facts) -> LocalizedStringResource {
    guard let progress = facts.progress else { return "Getting started" }
    let what: LocalizedStringResource =
      switch progress.id {
      case .engine: "Downloading Windows support"
      case .graphics: "Downloading graphics files"
      case .assemble: "Putting the parts together"
      case .prefix: "Creating the Windows folder"
      case .configure: "Applying settings"
      case .steam: "Installing Steam"
      case .dx12: "Downloading DirectX 12 support"
      case nil: "\(progress.title)"
      }
    return "Step \(progress.step) of \(progress.total): \(String(localized: what))"
  }

  private static func steamTitle(_ facts: Facts) -> LocalizedStringResource {
    facts.steam.state == .updating ? "Steam is updating itself" : "Opening Steam"
  }

  private static func transferDetail(_ transfer: GameTransfer?) -> LocalizedStringResource {
    guard let transfer else { return "" }
    if transfer.measuresFiles {
      return "\(bytes(min(transfer.written, transfer.toStage))) of \(bytes(transfer.toStage))"
    }
    if transfer.isDownloading { return "\(bytes(transfer.downloaded)) of \(bytes(transfer.toDownload))" }
    return "Steam is writing the files"
  }

  private static func launchDetail(_ facts: Facts) -> LocalizedStringResource {
    switch facts.status?.status {
    case .steamWaitingLogin, .steamStarting: "Waiting for Steam to sign you in"
    case .steamUpdating, .steamRelaunch, .steamCheckingUpdates: "Steam is updating itself first"
    case .steamRestartSettings: "Restarting Steam for your new settings"
    case .steamRepair: "Steam got stuck and is restarting"
    case .launchUpdatingGame: "Steam updates the game first"
    case .beammpStarting, .beammpRunning, .beammpInstalled, .downloadStart: "Starting BeamMP"
    default: "Steam is preparing the game"
    }
  }
}

extension Notice {
  init?(_ facts: Facts, stage: Stage, diskName: String) {
    if stage.showsFailure, let failure = facts.failure {
      self = Problem(failure).notice(facts)
      return
    }
    switch stage {
    case .diskMissing:
      self.init(
        isProblem: true, title: "“\(diskName)” is not connected",
        text: "Your game is on that disk. Connect it and look again.")
    case .rosettaMissing:
      self.init(
        isProblem: false, title: "Your Mac needs Rosetta",
        text: "BeamNG.drive is an Intel program. Rosetta comes from Apple, and macOS asks for your password.")
    case .lowSpace:
      self.init(
        isProblem: true, title: "Not enough space",
        text: "BeamNG.drive needs about 70 GB. \(diskName) has \(Situation.bytes(facts.freeSpace ?? 0)) free.")
    case .welcome:
      self.init(
        isProblem: false, title: "Drive BeamNG on your Mac",
        text: "The game is made for Windows. BeamMac gets everything it needs and takes you through it in three steps.")
    case .steamLogin where facts.steam.state == .login:
      self.init(
        isProblem: false, title: "Steam is open",
        text: "Log in there with the account that owns BeamNG.drive. BeamMac continues on its own.")
    case .steamQuestion:
      self.init(isProblem: false, title: "Steam has a question", text: Self.question(facts.steam.question))
    default: return nil
    }
  }

  private static func question(_ id: String?) -> LocalizedStringResource {
    switch id {
    case "cloud-conflict":
      "Your saves on this Mac differ from the ones in Steam’s cloud. Steam asks which ones to keep and replaces the others. Compare the dates it shows."
    case "cloud-failed": "Steam could not load your saves from its cloud. You decide there whether to start anyway."
    default: "It needs an answer from you before the game starts."
    }
  }
}
