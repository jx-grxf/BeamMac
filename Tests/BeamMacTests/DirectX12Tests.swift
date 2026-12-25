import Foundation
import Testing
@testable import BeamMac

@MainActor
struct DirectX12Tests {
  private func failed(_ error: ScriptError, graphics: GraphicsAPI = .dx12, activity: Activity = .launch) -> Facts {
    var facts = Facts()
    facts.steam.state = .ready
    facts.graphics = graphics
    facts.failure = ScriptMessage(kind: .error, id: error.rawValue, text: "reason")
    facts.failedActivity = activity
    return facts
  }

  private func turn(_ facts: Facts) -> Situation.Turn {
    Situation(facts, stage: Stage(facts), profile: .balanced, frameLimit: 40, multiplayer: false).turn
  }

  @Test func argumentsForBothWays() {
    let launch = LaunchSettings()
    launch.useRecommended()
    #expect(launch.arguments.first == "--dxmt")
    launch.upscaler = .metalFX
    launch.graphics = .dx12
    #expect(launch.arguments.first == "--dx12")
    // MetalFX is DXMT's. The choice stays for the way back.
    #expect(launch.arguments.suffix(2) == ["--upscaler", "game"])
    launch.graphics = .dx11
    #expect(launch.arguments.suffix(2) == ["--upscaler", "metalfx"])
    launch.graphics = .dx12
    #expect(launch.changedCount == 2)
    launch.useRecommended()
    #expect(launch.graphics == .dx11)
    #expect(launch.changedCount == 0)
  }

  /// lib/common.sh has the same rule, checked in Tests/Scripts/dx12.sh.
  @Test func onlyNewD3DMetalWillDo() {
    for version in ["4.0b4", "4.0b10", "4.0", "4.0.1", "4.1b1", "5.0"] { #expect(GraphicsAPI.runsDX12(version), "\(version)") }
    for version in ["4.0b3", "4.0b1", "3.0", "2.1", "", "nonsense", nil] { #expect(!GraphicsAPI.runsDX12(version)) }
  }

  @Test func readsTheInstalledVersion() throws {
    let folder = try TestFolder()
    let home = BeamMacHome(scripts: folder.url, root: folder.url)
    #expect(home.d3dmetalVersion == nil)
    try folder.write(
      #"<plist version="1.0"><dict><key>CFBundleShortVersionString</key><string>4.0b4</string></dict></plist>"#,
      to: "engines/BeamNG D3DMetal.app/Contents/lib/external/D3DMetal.framework/Versions/A/Resources/Info.plist")
    #expect(home.d3dmetalVersion == "4.0b4")
  }

  @Test func gameSettingsFollowTheWay() throws {
    let folder = try TestFolder()
    let launch = LaunchSettings()
    launch.useRecommended()
    launch.frameLimit = 40
    launch.graphics = .dx12
    try GameSettings().write(to: folder.url, gameDirectory: folder.url, launch: launch)
    let data = try Data(contentsOf: folder.url.appending(path: "settings/settings.json"))
    let values = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(values["GraphicAntialiasType"] as? String == "fsrCustom")
    // Only DXMT paces frames for the game.
    #expect(values["fpsLimitEnabled"] as? Bool == true)
    #expect(values["fpsLimit"] as? Int == 40)
    launch.useRecommended()
  }

  @Test func aFailedStartLeadsBackToDirectX11() throws {
    for error in [ScriptError.launchGameExited, .launchNoGame, .launchFailed, .downloadNotFound, .launchDX12MacOS] {
      #expect(turn(failed(error)) == .yourTurn(.driveWithDX11), "\(error)")
      #expect(turn(failed(error, graphics: .dx11)) != .yourTurn(.driveWithDX11), "\(error)")
    }
    let facts = failed(.launchGameExited)
    let text = try #require(Notice(facts, stage: Stage(facts), diskName: "")).text
    #expect(text.key.contains("DirectX 12"))
  }

  @Test func otherFailuresKeepDirectX12() {
    for error in [ScriptError.launchCancelled, .steamStuck, .steamLoginTimeout, .launchUnanswered] {
      #expect(turn(failed(error)) == .yourTurn(.drive), "\(error)")
    }
    #expect(turn(failed(.settingsUnreadable)) == .yourTurn(.resetGameSettings))
    #expect(turn(failed(.downloadNotFound, activity: .setup)) != .yourTurn(.driveWithDX11))
  }

  @Test func noticesAGameThatClosesAtOnce() {
    let start = Date.now
    func closes(after seconds: TimeInterval, _ graphics: GraphicsAPI = .dx12, first: SteamState = .launching) -> Bool {
      var watch = EarlyExitWatch()
      _ = watch.closedEarly(first, graphics: graphics, now: start)
      _ = watch.closedEarly(.running, graphics: graphics, now: start)
      // Changing the setting while the game runs does not change the game.
      return watch.closedEarly(.ready, graphics: .dx11, now: start.addingTimeInterval(seconds))
    }
    #expect(closes(after: 10))
    #expect(!closes(after: 300))
    #expect(!closes(after: 10, .dx11))
    // Already running when BeamMac opened.
    #expect(!closes(after: 10, first: .running))
    var stopped = EarlyExitWatch()
    _ = stopped.closedEarly(.launching, graphics: .dx12, now: start)
    _ = stopped.closedEarly(.running, graphics: .dx12, now: start)
    #expect(stopped.graphics == .dx12)
    stopped.forget()
    let afterStop = stopped.closedEarly(.off, graphics: .dx12, now: start)
    #expect(!afterStop)
  }

  @Test func theDownloadShowsItsProgress() {
    var facts = Facts()
    facts.graphics = .dx12
    facts.activity = .launch
    facts.progress = ScriptProgress(step: 1, total: 1, id: .dx12, title: "", percent: 40)
    #expect(turn(facts) == .working(0.4))
    facts.progress = nil
    #expect(turn(facts) == .working(nil))
  }

  /// Every text about DirectX 12 has a German version.
  @Test func textsAreTranslated() throws {
    let catalog = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appending(path: "Resources/Localizable.xcstrings")
    let root = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: catalog)) as? [String: Any])
    let strings = try #require(root["strings"] as? [String: [String: Any]])
    let about = strings.filter { $0.key.contains("DirectX") }
    #expect(!about.isEmpty)
    for (key, entry) in about {
      #expect((entry["localizations"] as? [String: Any])?["de"] != nil, "\(key)")
    }
    let promise = "Sharper textures and newer effects. Little tested so far, the picture can have errors."
    #expect(strings[promise] != nil)
  }
}
