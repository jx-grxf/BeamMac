import Foundation

/// How much space each part takes. Every file counts once.
struct StorageUsage: Equatable, Sendable {
  var game: Int64 = 0
  var mods: Int64 = 0
  var shaders: Int64 = 0
  var downloads: Int64 = 0
  var support: Int64 = 0

  var total: Int64 { game + mods + shaders + downloads + support }

  static func measure(_ home: BeamMacHome) -> StorageUsage {
    var usage = StorageUsage()
    usage.game = home.gameDirectory.directorySize()
    usage.mods = home.modsDirectory()?.directorySize() ?? 0
    usage.shaders = home.shaderCache.directorySize()
    usage.downloads = home.root.appending(path: "downloads").directorySize()
    let everything = home.root.appending(path: "engines").directorySize() + home.data.directorySize()
    // A game in a Steam library elsewhere is not part of the data folder.
    let inside = home.gameDirectory.path.hasPrefix(home.data.path) ? usage.game : 0
    usage.support = max(0, everything - inside - usage.mods - usage.shaders)
    return usage
  }
}
