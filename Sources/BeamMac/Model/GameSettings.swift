import AppKit
import Foundation
import Observation

enum Profile: String, CaseIterable, Identifiable, Sendable {
  case smooth
  case balanced
  case pretty
  case custom

  var id: String { rawValue }

  static let presets: [Profile] = [.smooth, .balanced, .pretty]

  var title: LocalizedStringResource {
    switch self {
    case .smooth: "Smooth"
    case .balanced: "Balanced"
    case .pretty: "Beautiful"
    case .custom: "Custom"
    }
  }

  /// What the profile sets. No promise about speed: nobody measured that yet.
  var summary: LocalizedStringResource {
    switch self {
    case .smooth: "Simple graphics, no mirrors, no traffic."
    case .balanced: "Normal graphics with contact shadows, no mirrors, no traffic."
    case .pretty: "High graphics with mirrors, reflections and traffic."
    case .custom: "Your own values from Settings."
    }
  }

  func preset(refreshRate: Int) -> GamePreset? {
    // 40 fps is a third of 120 Hz and 30 fps half of 60 Hz, so every frame stays
    // up equally long. The CPU limits BeamNG, and more detail does not make it
    // faster, so no profile above Smooth asks for more than that.
    let steady = refreshRate % 40 == 0 ? 40 : 30
    return switch self {
    case .smooth:
      GamePreset(
        frameLimit: 60, quality: .low, screenSpaceShadows: false, grassDensity: 0.25, renderScale: 0.5,
        trafficCars: 2, parkedCars: 0)
    case .balanced:
      GamePreset(
        frameLimit: steady, quality: .normal, screenSpaceShadows: true, grassDensity: 0.5, renderScale: 0.5,
        trafficCars: 3, parkedCars: 3)
    case .pretty:
      GamePreset(
        frameLimit: steady, quality: .high, ambientOcclusion: true, depthOfField: true, screenSpaceShadows: true,
        mirrors: true, reflections: true, grassDensity: 0.75, renderScale: 0.67, trafficOnLoad: true,
        trafficCars: 5, parkedCars: 6)
    case .custom: nil
    }
  }
}

/// The values of a profile, so the text about it and the settings cannot differ.
struct GamePreset: Equatable, Sendable {
  var frameLimit: Int
  var quality: QualityLevel
  var ambientOcclusion = false
  var depthOfField = false
  var motionBlur = false
  var screenSpaceShadows: Bool
  var mirrors = false
  var reflections = false
  var grassDensity: Double
  var renderScale: Double
  var trafficOnLoad = false
  var trafficCars: Int
  var parkedCars: Int

  func differences(from other: GamePreset) -> Int {
    [
      frameLimit != other.frameLimit, quality != other.quality, ambientOcclusion != other.ambientOcclusion,
      depthOfField != other.depthOfField, motionBlur != other.motionBlur,
      screenSpaceShadows != other.screenSpaceShadows, mirrors != other.mirrors, reflections != other.reflections,
      grassDensity != other.grassDensity, renderScale != other.renderScale, trafficOnLoad != other.trafficOnLoad,
      trafficCars != other.trafficCars, parkedCars != other.parkedCars,
    ].filter { $0 }.count
  }
}

/// BeamNG's own quality presets; the values behind them come from the game's
/// settingsPresets.json, so they follow game updates.
enum QualityLevel: String, CaseIterable, Identifiable, Sendable {
  case lowest = "Lowest"
  case low = "Low"
  case normal = "Normal"
  case high = "High"
  case ultra = "Ultra"

  var id: String { rawValue }

  var title: LocalizedStringResource {
    switch self {
    case .lowest: "Very simple"
    case .low: "Simple"
    case .normal: "Normal"
    case .high: "High"
    case .ultra: "Ultra"
    }
  }
}

enum DisplayMode: String, CaseIterable, Identifiable {
  case borderless = "Borderless"
  case fullscreen = "Fullscreen"
  case window = "Window"

  var id: String { rawValue }

  var title: LocalizedStringResource {
    switch self {
    case .borderless: "Borderless"
    case .fullscreen: "Full Screen"
    case .window: "Window"
    }
  }
}

/// Settings BeamMac owns inside BeamNG. They are written into the game's
/// settings.json right before each launch, because the game rewrites that file
/// when it quits.
@MainActor
@Observable
final class GameSettings {
  private(set) var profile: Profile { didSet { save() } }

  var quality: QualityLevel { didSet { changed() } }
  var displayMode: DisplayMode { didSet { changed() } }
  var ambientOcclusion: Bool { didSet { changed() } }
  var depthOfField: Bool { didSet { changed() } }
  var motionBlur: Bool { didSet { changed() } }
  var screenSpaceShadows: Bool { didSet { changed() } }
  var mirrors: Bool { didSet { changed() } }
  var reflections: Bool { didSet { changed() } }
  var grassDensity: Double { didSet { changed() } }
  /// Share of the panel's pixels per axis the 3D world renders at when BeamNG
  /// upscales. 0.5 matches what MetalFX gets from a points-sized frame.
  var renderScale: Double { didSet { changed() } }
  var trafficOnLoad: Bool { didSet { changed() } }
  var trafficCars: Int { didSet { changed() } }
  var parkedCars: Int { didSet { changed() } }
  var wasdSteering: Bool { didSet { save() } }
  var quickKeys: Bool { didSet { save() } }

  static let trafficRange = 1...20
  static let parkedRange = 0...16
  // The bounds of BeamNG's GraphicUpscalingQuality.
  static let renderScaleRange = 0.33...1.0

  private var applying = false
  private let defaults = UserDefaults.standard

  init() {
    let d = UserDefaults.standard
    profile = Profile(rawValue: d.string(forKey: "game.profile") ?? "") ?? .balanced
    quality = QualityLevel(rawValue: d.string(forKey: "game.quality") ?? "") ?? .normal
    displayMode = DisplayMode(rawValue: d.string(forKey: "game.displayMode") ?? "") ?? .borderless
    ambientOcclusion = d.object(forKey: "game.ambientOcclusion") as? Bool ?? false
    depthOfField = d.object(forKey: "game.depthOfField") as? Bool ?? false
    motionBlur = d.object(forKey: "game.motionBlur") as? Bool ?? false
    screenSpaceShadows = d.object(forKey: "game.screenSpaceShadows") as? Bool ?? true
    mirrors = d.object(forKey: "game.mirrors") as? Bool ?? true
    reflections = d.object(forKey: "game.reflections") as? Bool ?? false
    grassDensity = d.object(forKey: "game.grassDensity") as? Double ?? 0.5
    renderScale = d.object(forKey: "game.renderScale") as? Double ?? 0.5
    trafficOnLoad = d.object(forKey: "game.trafficOnLoad") as? Bool ?? false
    trafficCars = d.object(forKey: "game.trafficCars") as? Int ?? 3
    parkedCars = d.object(forKey: "game.parkedCars") as? Int ?? 3
    wasdSteering = d.object(forKey: "game.wasdSteering") as? Bool ?? true
    quickKeys = d.bool(forKey: "game.quickKeys")
  }

  /// False until somebody, or the first start, picked a profile.
  static var hasStoredProfile: Bool { UserDefaults.standard.string(forKey: "game.profile") != nil }

  func apply(_ profile: Profile, launch: LaunchSettings) {
    guard let preset = profile.preset(refreshRate: Self.refreshRate) else {
      self.profile = .custom
      return
    }
    applying = true
    defer { applying = false }
    launch.frameLimit = preset.frameLimit
    quality = preset.quality
    ambientOcclusion = preset.ambientOcclusion
    depthOfField = preset.depthOfField
    motionBlur = preset.motionBlur
    screenSpaceShadows = preset.screenSpaceShadows
    mirrors = preset.mirrors
    reflections = preset.reflections
    grassDensity = preset.grassDensity
    renderScale = preset.renderScale
    trafficOnLoad = preset.trafficOnLoad
    trafficCars = preset.trafficCars
    parkedCars = preset.parkedCars
    self.profile = profile
    save()
  }

  private var current: GamePreset {
    GamePreset(
      frameLimit: 0, quality: quality, ambientOcclusion: ambientOcclusion, depthOfField: depthOfField,
      motionBlur: motionBlur, screenSpaceShadows: screenSpaceShadows, mirrors: mirrors, reflections: reflections,
      grassDensity: grassDensity, renderScale: renderScale, trafficOnLoad: trafficOnLoad, trafficCars: trafficCars,
      parkedCars: parkedCars)
  }

  func changedCount(from profile: Profile, frameLimit: Int) -> Int {
    guard let preset = profile.preset(refreshRate: Self.refreshRate) else { return 0 }
    var now = current
    now.frameLimit = frameLimit
    return now.differences(from: preset) + (displayMode == .borderless ? 0 : 1)
  }

  /// Call when a value outside this class that belongs to a profile changes.
  func markCustom() {
    guard !applying, profile != .custom else { return }
    profile = .custom
  }

  /// The resolution BeamNG has to use: the screen in points. Wine runs without
  /// Retina mode, and DXMT's MetalFX multiplies this by the backing scale.
  static var screenSize: (width: Int, height: Int) {
    guard let screen = NSScreen.gameScreen else { return (1920, 1080) }
    let frame = screen.frame
    return (Int(frame.width.rounded()), Int(frame.height.rounded()))
  }

  static var backingScale: Double { Double(NSScreen.gameScreen?.backingScaleFactor ?? 2) }

  static var refreshRate: Int {
    max(60, NSScreen.gameScreen?.maximumFramesPerSecond ?? 60)
  }

  /// BeamNG saves the size a player gives its window as the resolution. Without
  /// one that fits, the window leaves room for its title bar and other apps.
  private static func windowSize(
    on screen: (width: Int, height: Int), saved values: [String: Any]
  ) -> (width: Int, height: Int) {
    let saved = (values["GraphicDisplayResolutions"] as? String ?? "").split(separator: " ").compactMap { Int($0) }
    if values["GraphicDisplayModes"] as? String == DisplayMode.window.rawValue, saved.count == 2,
      (640...screen.width).contains(saved[0]), (400..<screen.height).contains(saved[1]) {
      return (saved[0], saved[1])
    }
    return (screen.width * 4 / 5, screen.height * 4 / 5)
  }

  func write(to userFolder: URL, gameDirectory: URL, launch: LaunchSettings) throws {
    let settingsURL = userFolder.appending(path: "settings/settings.json")
    // A file that exists but does not parse stops the launch: writing only our
    // keys would throw away every other setting the player made.
    var values = FileManager.default.fileExists(atPath: settingsURL.path) ? try Self.readJSON(settingsURL) : [:]

    let presetsURL = gameDirectory.appending(path: "lua/ge/extensions/core/settings/settingsPresets.json")
    if let presets = try? Self.readJSON(presetsURL), let preset = presets[quality.rawValue] as? [String: Any] {
      values.merge(preset) { _, new in new }
    }

    let size = Self.screenSize
    // bin/beamng turns Retina mode on for everything but MetalFX; the size here
    // has to be in the same unit, or the picture fills a quarter of the screen.
    let pixels = launch.effectiveUpscaler.rendersInPixels ? Self.backingScale : 1
    values["GraphicOverallQuality"] = "Custom"
    let screen = (width: Int(Double(size.width) * pixels), height: Int(Double(size.height) * pixels))
    let resolution = displayMode == .window ? Self.windowSize(on: screen, saved: values) : screen
    values["GraphicDisplayModes"] = displayMode.rawValue
    values["GraphicDisplayResolutions"] = "\(resolution.width) \(resolution.height)"
    // BeamNG caps its HTML UI at 1080 lines by default and stretches it above
    // that, which blurs every menu on a Retina panel.
    values["uiUpscaling"] = launch.gamePack ? 0 : 1080
    switch launch.effectiveUpscaler {
    case .game:
      // BeamNG has its temporal upscalers only with DirectX 12. With 11 it falls
      // back to SMAA and stretches the smaller picture.
      values["GraphicAntialias"] = 4
      // DirectX 12 has no such extension, but there BeamNG's own FSR works on
      // every GPU.
      values["GraphicAntialiasType"] = launch.graphics == .dx12 ? "fsrCustom" : "dlss"
      values["GraphicUpscalingQuality"] = renderScale
    case .metalFX, .off:
      values["GraphicAntialias"] = 4
      values["GraphicAntialiasType"] = "fxaa"
      values["GraphicUpscalingQuality"] = 1
    }
    values["GraphicDisplayRefreshRates"] = Self.refreshRate
    // The game derives the on/off switch from the quality, so a preset's quality
    // would turn the effect back on.
    values["PostFXSSAOGeneralEnabled"] = ambientOcclusion
    values["PostFXSSAOGeneralQuality"] = Self.level(values["PostFXSSAOGeneralQuality"], isOn: ambientOcclusion, off: "Off")
    values["PostFXDOFGeneralEnabled"] = depthOfField
    values["PostFXMotionBlurEnabled"] = motionBlur
    values["PostFXScreenSpaceShadowsEnabled"] = screenSpaceShadows
    // BeamNG 0.41 dropped the separate switches for these two.
    values["GraphicDynMirrorsQuality"] = Self.level(values["GraphicDynMirrorsQuality"], isOn: mirrors, off: "Disabled")
    values["GraphicDynReflectionQuality"] = Self.level(
      values["GraphicDynReflectionQuality"], isOn: reflections, off: "Disabled")
    values["GraphicGrassDensity"] = grassDensity
    // 0 means "pick by core count" in BeamNG, and Wine reports all 15 cores.
    values["trafficAmount"] = max(trafficCars, Self.trafficRange.lowerBound)
    values["trafficLoadForFreeroam"] = trafficOnLoad
    values["trafficParkedVehicles"] = parkedCars > 0
    values["trafficParkingAmount"] = max(parkedCars, 1)
    // DXMT paces frames through Metal; the game's own limiter and vsync only
    // add latency on top. Other backends fall back to the game's limiter.
    // Without the pack the game limits and syncs itself, as it would under plain Wine.
    values["vsync"] = !launch.gamePack
    let gameLimiter = (launch.graphics != .dx11 || !launch.gamePack) && launch.frameLimit > 0
    values["fpsLimitEnabled"] = gameLimiter
    if gameLimiter { values["fpsLimit"] = launch.frameLimit }

    try Self.writeJSON(values, to: settingsURL)
    try writeKeyboardMap(in: userFolder)
  }

  /// The preset's level for an effect that is on, or Normal where the preset
  /// leaves it off.
  private static func level(_ preset: Any?, isOn: Bool, off: String) -> String {
    guard isOn else { return off }
    guard let preset = preset as? String, preset != off else { return "Normal" }
    return preset
  }

  private static let wasdBindings: [[String: String]] = [
    ["control": "w", "action": "accelerate"],
    ["control": "s", "action": "brake"],
    ["control": "a", "action": "steer_left"],
    ["control": "d", "action": "steer_right"],
  ]
  private static let arrowBindings: [[String: String]] = [
    ["control": "up", "action": "accelerate"],
    ["control": "down", "action": "brake"],
    ["control": "left", "action": "steer_left"],
    ["control": "right", "action": "steer_right"],
  ]
  /// FILTER_PAD in BeamNG's inputFilters.lua. For keys the game takes a third of
  /// a second to full throttle and over half a second to full lock; as a gamepad
  /// the pedals follow at once, and steering is quicker but still eased.
  private static let padFilter = 1

  /// BeamNG drives with the arrow keys and moves the free camera with WASD.
  /// The diff adds WASD to driving and keeps every default binding. Bindings
  /// the player set in the game live in the same file and stay untouched.
  private func writeKeyboardMap(in userFolder: URL) throws {
    let url = userFolder.appending(path: "settings/inputmaps/keyboard.diff")
    let exists = FileManager.default.fileExists(atPath: url.path)
    guard wasdSteering || quickKeys || exists else { return }
    var diff = exists ? try Self.readJSON(url) : ["displayName": "Keyboard", "imagePack": "keyboard", "version": 1]
    let matches = { (binding: [String: Any], list: [[String: String]]) in
      list.contains { $0["control"] == binding["control"] as? String && $0["action"] == binding["action"] as? String }
    }
    let isOurs = { (binding: Any) in
      guard let binding = binding as? [String: Any] else { return false }
      if matches(binding, Self.wasdBindings) { return true }
      // The arrow keys are the game's own, so an entry with anything besides our
      // filter is the player's.
      return matches(binding, Self.arrowBindings) && binding.count == 3
        && (binding["filterType"] as? NSNumber)?.intValue == Self.padFilter
    }
    var bindings = ((diff["bindings"] as? [Any]) ?? []).filter { !isOurs($0) }
    let taken = bindings.compactMap { $0 as? [String: Any] }
    let removed = (diff["removed"] as? [[String: Any]]) ?? []
    var ours: [[String: Any]] = wasdSteering ? Self.wasdBindings : []
    if quickKeys {
      ours += Self.arrowBindings.filter { arrow in !(taken + removed).contains { matches($0, [arrow]) } }
      ours = ours.map { $0.merging(["filterType": Self.padFilter]) { $1 } }
    }
    bindings += ours as [Any]
    if bindings.isEmpty && Set(diff.keys).isSubset(of: ["displayName", "imagePack", "version", "bindings"]) {
      if exists { try FileManager.default.removeItem(at: url) }
      return
    }
    diff["bindings"] = bindings
    try Self.writeJSON(diff, to: url)
  }

  private func changed() {
    markCustom()
    save()
  }

  private func save() {
    defaults.set(profile.rawValue, forKey: "game.profile")
    defaults.set(quality.rawValue, forKey: "game.quality")
    defaults.set(displayMode.rawValue, forKey: "game.displayMode")
    defaults.set(ambientOcclusion, forKey: "game.ambientOcclusion")
    defaults.set(depthOfField, forKey: "game.depthOfField")
    defaults.set(motionBlur, forKey: "game.motionBlur")
    defaults.set(screenSpaceShadows, forKey: "game.screenSpaceShadows")
    defaults.set(mirrors, forKey: "game.mirrors")
    defaults.set(reflections, forKey: "game.reflections")
    defaults.set(grassDensity, forKey: "game.grassDensity")
    defaults.set(renderScale, forKey: "game.renderScale")
    defaults.set(trafficOnLoad, forKey: "game.trafficOnLoad")
    defaults.set(trafficCars, forKey: "game.trafficCars")
    defaults.set(parkedCars, forKey: "game.parkedCars")
    defaults.set(wasdSteering, forKey: "game.wasdSteering")
    defaults.set(quickKeys, forKey: "game.quickKeys")
  }

  private static func readJSON(_ url: URL) throws -> [String: Any] {
    var data = try Data(contentsOf: url)
    // BeamNG writes some files with a UTF-8 byte order mark.
    if data.starts(with: [0xEF, 0xBB, 0xBF]) { data.removeFirst(3) }
    return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
  }

  private static func writeJSON(_ object: [String: Any], to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    try data.write(to: url, options: .atomic)
  }
}
