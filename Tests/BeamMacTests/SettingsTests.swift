import Foundation
import Testing
@testable import BeamMac

@MainActor
struct SettingsTests {
  @Test func profilesGetHeavierInOrder() throws {
    for rate in [60, 100, 120] {
      let presets = try Profile.presets.map { try #require($0.preset(refreshRate: rate)) }
      #expect(presets.map(\.frameLimit) == presets.map(\.frameLimit).sorted(by: >))
      #expect(presets.map(\.grassDensity) == presets.map(\.grassDensity).sorted())
      // Every limit has to divide the refresh rate, or frames stay up unevenly.
      if rate != 100 { #expect(presets.allSatisfy { rate % $0.frameLimit == 0 }) }
    }
  }

  @Test func suggestionFollowsTheChip() {
    #expect(Machine(chip: "Apple M1", memory: 8 << 30).suggestedProfile == .smooth)
    #expect(Machine(chip: "Apple M4", memory: 32 << 30).suggestedProfile == .smooth)
    #expect(Machine(chip: "Apple M3 Pro", memory: 18 << 30).suggestedProfile == .balanced)
    #expect(Machine(chip: "Apple M5 Max", memory: 48 << 30).suggestedProfile == .balanced)
  }

  @Test func changesAreCountedAndSetBack() {
    let launch = LaunchSettings()
    let game = GameSettings()
    launch.useRecommended()
    game.displayMode = .borderless
    game.apply(.balanced, launch: launch)
    #expect(game.profile == .balanced)
    #expect(game.changedCount(from: .balanced, frameLimit: launch.frameLimit) + launch.changedCount == 0)
    game.mirrors.toggle()
    launch.metalHUD = true
    #expect(game.profile == .custom)
    #expect(game.changedCount(from: .balanced, frameLimit: launch.frameLimit) == 1)
    #expect(launch.changedCount == 1)
  }

  /// The size has to match bin/beamng, which turns Retina mode on for everything but MetalFX.
  @Test func resolutionIsInTheUnitWineUses() throws {
    let folder = try TestFolder()
    let launch = LaunchSettings()
    let game = GameSettings()
    let width = GameSettings.screenSize.width
    for (pack, upscaler, scale) in [
      (true, Upscaler.game, GameSettings.backingScale), (true, .off, GameSettings.backingScale), (true, .metalFX, 1),
      (false, .metalFX, GameSettings.backingScale),
    ] {
      launch.gamePack = pack
      launch.upscaler = upscaler
      try game.write(to: folder.url, gameDirectory: folder.url, launch: launch)
      let data = try Data(contentsOf: folder.url.appending(path: "settings/settings.json"))
      let values = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
      let resolution = try #require(values["GraphicDisplayResolutions"] as? String)
      #expect(resolution.hasPrefix("\(Int(Double(width) * scale)) "), "\(pack) \(upscaler)")
    }
    launch.useRecommended()
  }

  @Test func windowKeepsTheSizeThePlayerGaveIt() throws {
    let folder = try TestFolder()
    let launch = LaunchSettings()
    let game = GameSettings()
    launch.useRecommended()
    launch.upscaler = .metalFX
    let before = game.displayMode
    defer {
      game.displayMode = before
      launch.useRecommended()
    }
    game.displayMode = .window
    func resolution(after mode: String, _ size: String) throws -> String? {
      try folder.write(
        #"{"GraphicDisplayModes": "\#(mode)", "GraphicDisplayResolutions": "\#(size)"}"#, to: "settings/settings.json")
      try game.write(to: folder.url, gameDirectory: folder.url, launch: launch)
      let data = try Data(contentsOf: folder.url.appending(path: "settings/settings.json"))
      let values = try JSONSerialization.jsonObject(with: data) as? [String: Any]
      return values?["GraphicDisplayResolutions"] as? String
    }
    let screen = GameSettings.screenSize
    let fresh = "\(screen.width * 4 / 5) \(screen.height * 4 / 5)"
    #expect(try resolution(after: "Window", "800 500") == "800 500")
    #expect(try resolution(after: "Borderless", "800 500") == fresh)
    #expect(try resolution(after: "Window", "\(screen.width) \(screen.height)") == fresh)
    #expect(try resolution(after: "Window", "nonsense") == fresh)
  }

  @Test func quickKeysComeAndGoWithoutTouchingThePlayersBindings() throws {
    let folder = try TestFolder()
    let launch = LaunchSettings()
    let game = GameSettings()
    let before = (game.wasdSteering, game.quickKeys)
    defer { (game.wasdSteering, game.quickKeys) = before }
    let map = "settings/inputmaps/keyboard.diff"
    // The player tuned the up arrow and took the right arrow off steering.
    try folder.write(
      #"{"version": 1, "bindings": [{"control": "up", "action": "accelerate", "filterType": 2}, {"control": "h", "action": "horn"}], "removed": [{"control": "right", "action": "steer_right"}]}"#,
      to: map)
    func filters() throws -> [String: Int] {
      try game.write(to: folder.url, gameDirectory: folder.url, launch: launch)
      let data = try Data(contentsOf: folder.url.appending(path: map))
      let diff = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
      let bindings = try #require(diff["bindings"] as? [[String: Any]])
      return Dictionary(uniqueKeysWithValues: bindings.map { ($0["control"] as? String ?? "", $0["filterType"] as? Int ?? -1) })
    }
    (game.wasdSteering, game.quickKeys) = (true, true)
    let quick = ["w": 1, "a": 1, "s": 1, "d": 1, "down": 1, "left": 1, "up": 2, "h": -1]
    #expect(try filters() == quick)
    #expect(try filters() == quick)
    game.quickKeys = false
    #expect(try filters() == ["w": -1, "a": -1, "s": -1, "d": -1, "up": 2, "h": -1])
    game.wasdSteering = false
    #expect(try filters() == ["up": 2, "h": -1])
  }

  /// BeamNG turns these effects on and off through their quality, which every preset sets.
  @Test func effectsStayOffWhateverThePresetSays() throws {
    let folder = try TestFolder()
    let launch = LaunchSettings()
    let game = GameSettings()
    let before = (game.quality, game.ambientOcclusion, game.mirrors, game.reflections)
    defer { (game.quality, game.ambientOcclusion, game.mirrors, game.reflections) = before }
    try folder.write(
      #"{"High": {"PostFXSSAOGeneralQuality": "High", "GraphicDynMirrorsQuality": "High", "GraphicDynReflectionQuality": "Disabled"}}"#,
      to: "lua/ge/extensions/core/settings/settingsPresets.json")
    game.quality = .high
    func levels(on: Bool) throws -> [String?] {
      (game.ambientOcclusion, game.mirrors, game.reflections) = (on, on, on)
      try game.write(to: folder.url, gameDirectory: folder.url, launch: launch)
      let data = try Data(contentsOf: folder.url.appending(path: "settings/settings.json"))
      let values = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
      return ["PostFXSSAOGeneralQuality", "GraphicDynMirrorsQuality", "GraphicDynReflectionQuality"].map { values[$0] as? String }
    }
    #expect(try levels(on: false) == ["Off", "Disabled", "Disabled"])
    #expect(try levels(on: true) == ["High", "High", "Normal"])
  }

  @Test func damagedGameSettingsAreNotOverwritten() throws {
    let folder = try TestFolder()
    try folder.write("{ broken", to: "settings/settings.json")
    #expect(throws: (any Error).self) {
      try GameSettings().write(to: folder.url, gameDirectory: folder.url, launch: LaunchSettings())
    }
    #expect(folder.read("settings/settings.json") == "{ broken")
  }

  @Test func versionsCompareAsNumbers() {
    #expect(UpdateService.isNewer("v0.10.0", than: "0.9.3"))
    #expect(UpdateService.isNewer("v1.0", than: "0.9.3"))
    #expect(!UpdateService.isNewer("v0.2.0", than: "0.2"))
    #expect(!UpdateService.isNewer("v0.1.9", than: "0.2.0"))
    #expect(!UpdateService.isNewer("nightly", than: "0.2.0"))
  }

  @Test func movingToApplicationsReplacesOnlyTheApp() throws {
    let folder = try TestFolder()
    try folder.write("new", to: "dmg/BeamMacTest.app/Contents/version")
    try folder.write("other", to: "Applications/Other.app/Contents/version")
    let target = try AppMover.install(
      folder.url.appending(path: "dmg/BeamMacTest.app"), into: folder.url.appending(path: "Applications"))
    #expect(try String(contentsOf: target.appending(path: "Contents/version"), encoding: .utf8) == "new")
    let left = try FileManager.default.contentsOfDirectory(atPath: folder.url.appending(path: "Applications").path)
    #expect(left.sorted() == ["BeamMacTest.app", "Other.app"])
    #expect(!AppMover.isOnDiskImage(folder.url))
  }

  @Test func betaUsersStayOnBeta() {
    #expect(UpdateService.Channel.initial(saved: nil, version: "0.2.0") == .stable)
    #expect(UpdateService.Channel.initial(saved: nil, version: "0.3.0-beta.1") == .beta)
    #expect(UpdateService.Channel.initial(saved: "stable", version: "0.3.0-beta.1") == .stable)
  }

  @Test func releaseNotesBecomeBlocks() {
    #expect(ReleaseNotes.blocks("Intro.\n\n**App**\n- One\n**New:** text") == [
      .paragraph("Intro."), .heading("App"), .bullet("One"), .paragraph("**New:** text"),
    ])
  }

  @Test func readsGitHubsRelease() throws {
    let json = #"{"tag_name":"v0.3.0","html_url":"https://github.com/jx-grxf/BeamMac/releases/tag/v0.3.0","draft":false}"#
    let release = try UpdateService.decoder.decode(UpdateService.Release.self, from: Data(json.utf8))
    #expect(release.version == "0.3.0")
  }
}
