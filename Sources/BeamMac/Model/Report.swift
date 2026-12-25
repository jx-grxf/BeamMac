import Foundation

/// The text behind "Copy Report". It goes into public issues, so names and
/// paths of the user stay out.
struct Report {
  var version: String
  var system: String
  var mac: String
  var state: String
  var failure: ScriptMessage?
  var settings: [(String, String)]
  var mods: Int
  var log: [String]
  var userName = NSUserName()
  var fullName = NSFullUserName()

  static let logLines = 80

  var text: String {
    var lines = ["BeamMac \(version)", system, mac, "State: \(state)"]
    if let failure {
      let values = failure.values.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
      lines.append("Error: \(failure.id) \(values)".trimmingCharacters(in: .whitespaces))
      lines.append(failure.text)
    }
    lines.append("Settings: " + settings.map { "\($0.0)=\($0.1)" }.joined(separator: ", "))
    lines.append("Mods: \(mods)")
    lines.append("")
    lines += log.suffix(Self.logLines)
    return clean(lines.joined(separator: "\n"))
  }

  func clean(_ text: String) -> String {
    var result = text.replacing(/\/Users\/[^\/\s"']+/, with: "~")
      .replacing(/([Uu]sers\\+)[^\\\s"']+/) { "\($0.output.1)user" }
      // SteamID64, and account names Steam prints next to a login.
      .replacing(/\b7656119\d{10}\b/, with: "<steam-id>")
      .replacing(/(?i)(account(?:name)?["'\s:=]+)[^\s"',]+/) { "\($0.output.1)<account>" }
      .replacing(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/, with: "<mail>")
    for name in [fullName, userName] where name.count > 2 {
      result = result.replacingOccurrences(of: name, with: "user", options: .caseInsensitive)
    }
    return result
  }
}
