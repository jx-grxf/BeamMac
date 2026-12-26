import AppKit
import Foundation
import Observation

/// Which Direct3D the game uses. D3DMetal with DirectX 11 and WineD3D stay in
/// bin/beamng for comparisons; here they would only be slower ways to the same picture.
enum GraphicsAPI: String, CaseIterable, Identifiable, Sendable {
  /// On DXMT.
  case dx11
  /// On Apple's D3DMetal, a beta.
  case dx12

  var id: String { rawValue }

  // Product names, the same in every language.
  var title: String {
    switch self {
    case .dx11: "DirectX 11"
    case .dx12: "DirectX 12"
    }
  }

  var isBeta: Bool { self == .dx12 }

  var flag: String {
    switch self {
    case .dx11: "--dxmt"
    case .dx12: "--dx12"
    }
  }

  /// Same rule as `runs_dx12` in lib/common.sh: 4.0b4 or newer.
  static func runsDX12(_ version: String?) -> Bool {
    guard let match = version?.wholeMatch(of: /(\d+)\.(\d+)(?:\.\d+)*(?:b(\d+))?/),
      let major = Int(match.1), let minor = Int(match.2)
    else { return false }
    let beta = match.3.flatMap { Int($0) } ?? .max
    return (major, minor, beta) >= (4, 0, 4)
  }

  /// From the Read Me of D3DMetal 4; bin/beamng checks the same.
  static let dx12MacOS = 15

  static var isDX12Supported: Bool {
    ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: dx12MacOS, minorVersion: 0, patchVersion: 0))
  }
}

/// Who scales the image up to the panel's pixels. The values match the
/// `--upscaler` modes of bin/beamng.
enum Upscaler: String, CaseIterable, Identifiable {
  case game
  case metalFX = "metalfx"
  case off

  var id: String { rawValue }

  var title: LocalizedStringResource {
    switch self {
    case .game: "BeamNG"
    case .metalFX: "MetalFX"
    case .off: "Off"
    }
  }

  var caption: LocalizedStringResource {
    switch self {
    case .game: "Only the 3D world is scaled up, with a simpler method. Menus and text stay sharp."
    case .metalFX: "The whole picture is scaled up, text included. Softer, and the least work for the Mac."
    case .off: "Every pixel is drawn. Sharp, and by far the slowest."
    }
  }

  /// The game sees the screen in pixels unless DXMT's MetalFX does the scaling.
  var rendersInPixels: Bool { self != .metalFX }

  static var choices: [Upscaler] { [.metalFX, .game, .off] }
}

extension NSScreen {
  /// Wine's primary monitor is the display with the menu bar. NSScreen.main
  /// follows BeamMac's own window instead, which may sit on another display.
  static var gameScreen: NSScreen? { screens.first }
}

@MainActor
@Observable
final class LaunchSettings {
  var graphics: GraphicsAPI { didSet { save() } }
  var metalHUD: Bool { didSet { save() } }
  var upscaler: Upscaler { didSet { save() } }
  var frameLimit: Int { didSet { save() } }
  var lowLatency: Bool { didSet { save() } }
  /// Off starts the game the way Wine alone would, so the pack can be measured.
  var gamePack: Bool { didSet { save() } }

  static let frameLimits = [0, 30, 40, 60, 120]

  /// Without the pack bin/beamng starts with `--stock`, which means no upscaling.
  /// MetalFX is DXMT's, so with DirectX 12 the game always scales by itself.
  var effectiveUpscaler: Upscaler {
    guard gamePack else { return .off }
    return graphics == .dx12 ? .game : upscaler
  }

  /// DXMT multiplies the game's resolution by this factor. The game renders at
  /// the screen size in points, so the backing scale lands on the panel's pixels.
  static var upscale: Double { Double(NSScreen.gameScreen?.backingScaleFactor ?? 2) }

  private let defaults = UserDefaults.standard

  init() {
    let saved = GraphicsAPI(rawValue: defaults.string(forKey: "graphicsAPI") ?? "") ?? .dx11
    graphics = saved == .dx12 && !GraphicsAPI.isDX12Supported ? .dx11 : saved
    metalHUD = defaults.bool(forKey: "metalHUD")
    if let saved = Upscaler(rawValue: defaults.string(forKey: "upscaler") ?? "") {
      upscaler = saved
    } else {
      // Before the choice existed, MetalFX was a switch; off meant native.
      upscaler = defaults.object(forKey: "metalFX") as? Bool == false ? .off : .metalFX
    }
    frameLimit = defaults.object(forKey: "frameLimit") as? Int ?? 60
    lowLatency = defaults.object(forKey: "lowLatency") as? Bool ?? true
    gamePack = defaults.object(forKey: "gamePack") as? Bool ?? true
    if !Upscaler.choices.contains(upscaler) { upscaler = .metalFX }
  }

  var arguments: [String] {
    var args = [graphics.flag, "--scale", String(Int(Self.upscale))]
    if metalHUD { args.append("--hud") }
    if gamePack {
      args += ["--upscaler", effectiveUpscaler.rawValue]
    } else {
      args.append("--stock")
    }
    return args
  }

  func writeDXMTConfig(to url: URL) throws {
    var lines = ["# Written by BeamMac. Change these values in the app."]
    lines.append("dxgi.handleAltTab = True")
    if gamePack {
      if frameLimit > 0 { lines.append("d3d11.preferredMaxFrameRate = \(frameLimit)") }
      lines.append("d3d11.metalSpatialUpscaleFactor = \(String(format: "%.2f", Self.upscale))")
      // DXMT lets the CPU run up to three frames ahead. One would make the game
      // thread wait for DXMT's encoder thread and the GPU every frame, which
      // costs frames while BeamNG is CPU-bound; two keeps them overlapping.
      if lowLatency { lines.append("dxgi.maxFrameLatency = 2") }
    }
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
  }

  func useRecommended() {
    graphics = .dx11
    metalHUD = false
    upscaler = .metalFX
    lowLatency = true
    gamePack = true
  }

  /// How many values of this page differ from the recommended ones.
  var changedCount: Int {
    [graphics != .dx11, metalHUD, upscaler != .metalFX, !lowLatency, !gamePack].filter { $0 }.count
  }

  private func save() {
    defaults.set(graphics.rawValue, forKey: "graphicsAPI")
    defaults.set(metalHUD, forKey: "metalHUD")
    defaults.set(upscaler.rawValue, forKey: "upscaler")
    defaults.set(frameLimit, forKey: "frameLimit")
    defaults.set(lowLatency, forKey: "lowLatency")
    defaults.set(gamePack, forKey: "gamePack")
  }
}
