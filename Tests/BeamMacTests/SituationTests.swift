import Foundation
import Testing
@testable import BeamMac

struct SituationTests {
  private var ready: Facts {
    var facts = Facts()
    facts.steam.state = .ready
    facts.freeSpace = 200_000_000_000
    return facts
  }

  private var fresh: Facts {
    var facts = ready
    (facts.isSetUp, facts.gameInstalled, facts.loggedIn) = (false, false, false)
    facts.steam.state = .off
    return facts
  }

  private func situation(_ facts: Facts) -> Situation {
    Situation(facts, stage: Stage(facts), profile: .balanced, frameLimit: 40, multiplayer: false)
  }

  private func failure(_ error: ScriptError) -> ScriptMessage {
    ScriptMessage(kind: .error, id: error.rawValue, text: "reason")
  }

  @Test func setupGoesThroughItsStages() {
    var facts = fresh
    #expect(Stage(facts) == .welcome)
    facts.freeSpace = 40_000_000_000
    #expect(Stage(facts) == .lowSpace)
    facts.rosetta = false
    #expect(Stage(facts) == .rosettaMissing)
    facts = fresh
    facts.activity = .setup
    #expect(Stage(facts) == .installing)
    facts.activity = nil
    facts.isSetUp = true
    #expect(Stage(facts) == .steamLogin)
    facts.loggedIn = true
    #expect(Stage(facts) == .gameMissing)
    facts.transfer = GameTransfer(downloaded: 1, toDownload: 55_000_000_000, staged: 0, toStage: 0, paused: false)
    #expect(Stage(facts) == .downloading)
    facts.transfer = nil
    facts.gameInstalled = true
    #expect(Stage(facts) == .ready)
  }

  @Test func missingDiskWinsOverSetup() {
    var facts = fresh
    facts.diskMissing = true
    #expect(Stage(facts) == .diskMissing)
    #expect(situation(facts).turn == .yourTurn(.lookAgain))
  }

  @Test func onlyReadyOffersToDrive() {
    for state in SteamState.allCases {
      var facts = ready
      facts.steam.state = state
      if Stage(facts) != .ready { #expect(situation(facts).turn != .yourTurn(.drive), "\(state)") }
    }
    #expect(situation(ready).turn == .yourTurn(.drive))
  }

  /// The game runs without any script waiting for it, also after BeamMac was restarted.
  @Test func runningGameHidesAnOldFailure() {
    var facts = ready
    facts.failure = failure(.launchFailed)
    facts.steam.state = .running
    #expect(Stage(facts) == .running)
    #expect(situation(facts).turn == .running)
    #expect(Notice(facts, stage: .running, diskName: "") == nil)
  }

  @Test func questionInSteamInterruptsTheStart() {
    var facts = ready
    facts.activity = .launch
    facts.steam.state = .question
    #expect(situation(facts).turn == .yourTurn(.showSteam))
  }

  @Test func retryRepeatsWhatFailed() {
    var facts = ready
    facts.failure = failure(.launchFailed)
    facts.failedActivity = .launch
    #expect(situation(facts).turn == .yourTurn(.drive))
    facts.gameInstalled = false
    facts.failure = failure(.steamStuck)
    facts.failedActivity = .installGame
    #expect(situation(facts).turn == .yourTurn(.installGame))
    facts = fresh
    facts.failure = failure(.downloadInterrupted)
    facts.failedActivity = .setup
    #expect(situation(facts).turn == .yourTurn(.setUp))
    #expect(SetupStep.install.progress(facts, stage: Stage(facts)) == .failed)
  }

  @Test func failuresLeadToTheirOwnFix() {
    var facts = ready
    let fixes: [(ScriptError, MainAction)] = [
      (.settingsUnreadable, .resetGameSettings), (.launchNotSetUp, .setUp), (.setupDiskSpace, .chooseDisk),
      (.setupRosettaMissing, .installRosetta),
    ]
    for (error, action) in fixes {
      facts.failure = failure(error)
      #expect(situation(facts).turn == .yourTurn(action))
    }
  }

  @Test func everyFailureHasATitle() {
    for error in ScriptError.allCases where ![.scriptExit, .scriptStart, .measureGameRunning, .measureNothing].contains(error) {
      #expect(Problem(failure(error)).title.key != "Something went wrong", "\(error)")
    }
  }

  @Test func smallUpdateIsNotAFreshDownload() {
    var facts = ready
    facts.transfer = GameTransfer(downloaded: 1, toDownload: 2_000_000_000, staged: 0, toStage: 0, paused: false)
    #expect(Stage(facts) == .updatingGame)
    #expect(!Stage(facts).isSetup)
  }

  @Test func notificationsOnlyForTheEndOfAWait() {
    #expect(Announcer.message(from: nil, to: .ready, failed: false) == nil)
    #expect(Announcer.message(from: .downloading, to: .ready, failed: false) == .gameReady)
    #expect(Announcer.message(from: .installing, to: .steamLogin, failed: false) == .loginNeeded)
    #expect(Announcer.message(from: .installing, to: .welcome, failed: true) == .setupStopped)
    #expect(Announcer.message(from: .starting, to: .ready, failed: false) == nil)
  }
}
