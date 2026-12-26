import Foundation

/// Notices a game with DirectX 12 that closes right after its start. With
/// DirectX 11 the same is left alone: there it is somebody who changed their mind.
struct EarlyExitWatch {
  /// Loading to the main menu takes about 25 seconds. Quitting on purpose this
  /// early is rare, and then the hint only offers DirectX 11.
  static let limit: TimeInterval = 45

  private var game: (since: Date, graphics: GraphicsAPI)?
  /// Nil until the first look: a game that was already there has no known start.
  private var before: SteamState?

  /// What the running game was started with.
  var graphics: GraphicsAPI? { game?.graphics }

  mutating func closedEarly(_ state: SteamState, graphics: GraphicsAPI, now: Date) -> Bool {
    defer { before = state }
    if state == .running {
      // The setting may change during the drive; the one at the start counts.
      if let before, before != .running { game = (now, graphics) }
      return false
    }
    guard let game else { return false }
    self.game = nil
    return game.graphics == .dx12 && now.timeIntervalSince(game.since) < Self.limit
  }

  /// BeamMac ends the game itself.
  mutating func forget() { game = nil }
}
