import Foundation

/// A failure in the reader's words: what happened, why, and what fixes it.
struct Problem {
  let failure: ScriptMessage

  init(_ failure: ScriptMessage) { self.failure = failure }

  func notice(_ facts: Facts) -> Notice {
    Notice(isProblem: true, title: title, text: offersDX11(facts) && isAboutTheGame ? Self.dx12Text : text)
  }

  private static let dx12Text: LocalizedStringResource =
    "It was started with DirectX 12, which is still a beta. DirectX 11 is the recommended way."

  /// The game did not come up. A failed download explains itself.
  private var isAboutTheGame: Bool {
    switch failure.error {
    case .launchGameExited, .launchNoGame, .launchFailed: true
    default: false
    }
  }

  var title: LocalizedStringResource {
    switch failure.error {
    case .downloadNotFound, .downloadHTTP, .downloadConnection, .downloadInterrupted, .downloadChecksum, .downloadWrite:
      "The download stopped"
    case .setupUnsupportedMac: "This Mac cannot run BeamNG.drive"
    case .setupRosettaMissing: "Your Mac needs Rosetta"
    case .setupNotWritable: "BeamMac cannot write to this folder"
    case .setupDiskSpace: "Not enough space"
    case .setupGameRunning: "BeamNG.drive is still running"
    case .setupAlreadyRunning: "Setup is already running"
    case .setupUnpackFailed, .setupPrefixFailed, .setupSteamFailed, .setupStepFailed: "Setup stopped"
    case .steamStuck, .steamClosed: "Steam doesn’t respond"
    case .steamLoginTimeout: "Nobody logged in to Steam"
    case .launchCancelled: "The start was cancelled in Steam"
    case .launchGameExited: "BeamNG.drive closed right away"
    case .launchNotSetUp, .launchBackendMissing: "Some files are missing"
    case .beammpUnreachable, .beammpVersion, .beammpChecksum, .beammpNoPort: "BeamMP didn’t start"
    case .settingsUnreadable: "The game’s settings are damaged"
    case .uninstallFailed, .uninstallNotOurs: "Not everything could be removed"
    case .launchDX12MacOS: "DirectX 12 needs a newer macOS"
    case .launchAlreadyStarting, .launchUnanswered, .launchFailed, .launchNoGame, .launchUnknownOption,
      .launchUnknownUpscaler:
      "BeamNG.drive didn’t start"
    case .scriptExit, .scriptStart, .measureGameRunning, .measureNothing, nil: "Something went wrong"
    }
  }

  /// The scripts phrase the reason themselves, in the app's language.
  var text: LocalizedStringResource {
    switch failure.error {
    case .settingsUnreadable:
      "BeamNG’s settings file cannot be read, probably after a crash. A fresh one fixes it; the old file stays next to it."
    case .scriptExit, .scriptStart: "One of BeamMac’s scripts ended without a reason. The report shows its last lines."
    default: "\(failure.text)"
    }
  }

  /// The start got far enough, or not far enough, for DirectX 12 to be the
  /// reason. Logins, dialogs and a stuck Steam have nothing to do with it.
  private var mayBeDX12: Bool {
    switch failure.error {
    case .launchGameExited, .launchNoGame, .launchFailed, .launchBackendMissing, .launchDX12MacOS, .scriptExit,
      .setupUnpackFailed, .downloadNotFound, .downloadHTTP, .downloadConnection, .downloadInterrupted,
      .downloadChecksum, .downloadWrite:
      true
    default: false
    }
  }

  /// True if the way out is DirectX 11.
  func offersDX11(_ facts: Facts) -> Bool {
    facts.graphics == .dx12 && facts.failedActivity == .launch && mayBeDX12
  }

  /// Nil where trying again makes no sense.
  func retry(_ facts: Facts, stage: Stage) -> Situation? {
    if offersDX11(facts) {
      return Situation(
        .yourTurn(.driveWithDX11), "Start with DirectX 11", "Switches back to the recommended graphics",
        symbol: "play.fill", verb: "Use DirectX 11", headline: title)
    }
    switch failure.error {
    case .setupUnsupportedMac, .uninstallFailed, .uninstallNotOurs: return nil
    case .setupRosettaMissing:
      return Situation(.yourTurn(.installRosetta), "Install Rosetta", "Apple’s translator for Intel programs", symbol: "arrow.down")
    case .setupDiskSpace, .setupNotWritable, .downloadWrite:
      return Situation(
        .yourTurn(.chooseDisk), "Choose Another Disk", "Or free up space and come back", symbol: "externaldrive",
        verb: "Choose Disk", headline: title)
    case .settingsUnreadable:
      return Situation(
        .yourTurn(.resetGameSettings), "Reset the Game’s Settings", "Your saves and cars stay", symbol: "arrow.counterclockwise",
        verb: "Reset", headline: title)
    case .launchNotSetUp, .launchBackendMissing:
      return Situation(
        .yourTurn(.setUp), "Repair Installation", "Your game, mods and saves stay", symbol: "wrench.adjustable",
        verb: "Repair", headline: title)
    default: break
    }
    let action: MainAction =
      switch facts.failedActivity {
      case .setup, .goBack: .setUp
      case .installGame: .installGame
      case .openSteam: .openSteam
      default: facts.isSetUp ? (facts.gameInstalled ? .drive : .installGame) : .setUp
      }
    let detail: LocalizedStringResource =
      switch action {
      case .setUp: "Finished parts are kept"
      default: "BeamMac restarts Steam if it has to"
      }
    return Situation(.yourTurn(action), "Try Again", detail, symbol: "arrow.clockwise", headline: title)
  }
}
