import Foundation
import Observation
import SwiftUI

struct SampleMod: Identifiable, Hashable {
  var name: String
  var size: Int64
  var isOn = true
  var isBroken = false
  var id: String { name }
}

enum AppLanguage: String, CaseIterable, Identifiable {
  case system, en, de

  var id: String { rawValue }

  /// Languages carry their own names, so everybody finds theirs.
  var title: LocalizedStringResource {
    switch self {
    case .system: "System"
    case .en: "English"
    case .de: "Deutsch"
    }
  }
}

struct UsagePart: Identifiable {
  var id: String
  var title: LocalizedStringResource
  var caption: LocalizedStringResource?
  var size: Int64
  var canClear = false
}

/// Sample data with the shape of AppModel, GameSettings and LaunchSettings.
/// Nothing in here reads or writes a real BeamMac install.
@MainActor
@Observable
final class LabModel {
  var stage: Stage
  var look: Look = .balanced
  var multiplayer = false

  var language = AppLanguage.system
  var openSteamEarly = true
  var notifies = true
  var menuBar = false
  var automaticUpdates = true
  var frameLimit = 40
  var sharpness = 0.5
  var displayMode = 0
  var shadows = true
  var occlusion = false
  var reflections = false
  var depthOfField = false
  var motionBlur = false

  var wasd = true
  var mirrors = false
  var trafficAtStart = false
  var trafficCars = 3
  var parkedCars = 3

  /// ARM (beta) joins here once there is a second engine to pick.
  let engines = ["Rosetta"]
  var engine = "Rosetta"
  var overlay = false
  var optimizations = true
  var upscaler = 0
  var lowLatency = true
  var translation = 0

  var lightColor = Theme.knob

  let macName = "MacBook Pro"
  let chip = "M5 Pro"
  let diskName = "Macintosh HD"
  var freeSpace: Int64 { stage == .lowSpace ? 38_000_000_000 : 412_000_000_000 }
  let controllerName = "DualSense"
  let controllerBattery = 0.8
  var mods = [
    SampleMod(name: "alpine_pass_map", size: 1_240_000_000),
    SampleMod(name: "county_fire_truck", size: 186_000_000),
    SampleMod(name: "old_town_parking", size: 74_300_000, isOn: false),
    SampleMod(name: "rally_suspension_pack", size: 12_800_000, isBroken: true),
  ]

  let usage = [
    UsagePart(id: "game", title: "BeamNG.drive", size: 55_000_000_000),
    UsagePart(id: "mods", title: "Mods", size: 1_513_100_000),
    UsagePart(id: "parts", title: "Steam and Windows support", size: 2_900_000_000),
    UsagePart(
      id: "cache", title: "Shader cache",
      caption: "Clearing it helps with picture errors. The next drive stutters at first.",
      size: 640_000_000, canClear: true),
  ]
  var usedSpace: Int64 { usage.reduce(0) { $0 + $1.size } }

  init(stage: Stage) { self.stage = stage }

  func pressMainButton() { stage = stage.next }

  var changedSettings: Int {
    [look != .balanced, frameLimit != 40, sharpness != 0.5, displayMode != 0, !shadows, occlusion, reflections,
     depthOfField, motionBlur, mirrors, trafficAtStart, trafficCars != 3, parkedCars != 3, overlay, !optimizations,
     upscaler != 0, !lowLatency, translation != 0].filter { $0 }.count
  }

  func useRecommended() {
    look = .balanced
    frameLimit = 40
    sharpness = 0.5
    displayMode = 0
    shadows = true
    (occlusion, reflections, depthOfField, motionBlur) = (false, false, false, false)
    (mirrors, trafficAtStart) = (false, false)
    (trafficCars, parkedCars) = (3, 3)
    (overlay, optimizations, lowLatency) = (false, true, true)
    (upscaler, translation) = (0, 0)
  }

  static func bytes(_ value: Int64) -> String {
    value.formatted(.byteCount(style: .file))
  }

  var situation: Situation {
    switch stage {
    case .welcome:
      Situation(
        turn: .yourTurn, title: "Set Up BeamNG.drive",
        detail: "Downloads \(Self.bytes(265_000_000)), then opens Steam",
        symbol: "arrow.down", verb: "Set Up")
    case .lowSpace:
      Situation(
        turn: .yourTurn, title: "Choose Another Disk",
        detail: "Or free up space and come back",
        symbol: "externaldrive", verb: "Choose Disk")
    case .installing:
      Situation(
        turn: .working(0.38), title: "Installing Windows support",
        detail: "Step \(2) of \(6): Downloading graphics files",
        symbol: "arrow.down", verb: "Installing")
    case .steamLogin:
      Situation(
        turn: .yourTurn, title: "Log In to Steam",
        detail: "In the Steam window",
        symbol: "macwindow", verb: "Show Steam")
    case .gameMissing:
      Situation(
        turn: .yourTurn, title: "Download BeamNG.drive",
        detail: "Steam asks where to put it. The suggestion is fine.",
        symbol: "arrow.down", verb: "Download")
    case .downloading:
      Situation(
        turn: .working(0.46), title: "Downloading BeamNG.drive",
        detail: "\(Self.bytes(25_300_000_000)) of \(Self.bytes(55_000_000_000))",
        symbol: "arrow.down", verb: "Downloading")
    case .downloadStopped:
      Situation(
        turn: .yourTurn, title: "Try Again",
        detail: "Finished parts are kept",
        symbol: "arrow.clockwise", verb: "Try Again")
    case .ready:
      Situation(
        turn: .yourTurn, title: "Drive",
        detail: multiplayer
          ? "\(String(localized: look.title)), multiplayer with BeamMP"
          : "\(String(localized: look.title)), up to \(look.frameLimit) fps",
        symbol: "play.fill", verb: "Drive")
    case .starting:
      Situation(
        turn: .working(nil), title: "Starting BeamNG.drive",
        detail: "Waiting for Steam to sign you in",
        symbol: "hourglass", verb: "Starting")
    case .running:
      Situation(
        turn: .running, title: "BeamNG.drive is running",
        detail: "Changes here apply at the next start",
        symbol: "stop.fill", verb: "Quit Game")
    case .launchFailed:
      Situation(
        turn: .yourTurn, title: "Restart Steam and Try Again",
        detail: "Takes about a minute",
        symbol: "arrow.clockwise", verb: "Restart Steam")
    }
  }

  var notice: Notice? {
    switch stage {
    case .welcome:
      Notice(
        isProblem: false, title: "Drive BeamNG on your Mac",
        text: "BeamNG.drive is made for Windows. BeamMac installs what it needs to run here and keeps it in one folder.")
    case .lowSpace:
      Notice(
        isProblem: true, title: "Not enough space",
        text: "BeamNG.drive needs about 70 GB. \(diskName) has \(Self.bytes(freeSpace)) free.")
    case .steamLogin:
      Notice(
        isProblem: false, title: "Steam is open",
        text: "Log in there with the account that owns BeamNG.drive. BeamMac continues on its own.")
    case .downloadStopped:
      Notice(
        isProblem: true, title: "The download stopped",
        text: "The internet connection dropped while BeamMac was downloading the graphics files.")
    case .launchFailed:
      Notice(
        isProblem: true, title: "BeamNG.drive didn’t start",
        text: "Steam didn’t accept the start within 30 seconds. It has probably stopped responding.")
    default: nil
    }
  }
}
