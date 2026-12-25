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

  @Test func readsGitHubsRelease() throws {
    let json = #"{"tag_name":"v0.3.0","html_url":"https://github.com/jx-grxf/BeamMac/releases/tag/v0.3.0","draft":false}"#
    let release = try UpdateService.decoder.decode(UpdateService.Release.self, from: Data(json.utf8))
    #expect(release.version == "0.3.0")
  }
}
