import AppKit

/// A standard alert with one or more ways to go on, plus Cancel.
struct Question {
  var title: LocalizedStringResource
  var text: LocalizedStringResource
  var buttons: [LocalizedStringResource]
  /// The index of the button that cannot be undone.
  var destructive: Int?

  @MainActor
  var alert: NSAlert {
    let alert = NSAlert(title, text)
    for (index, button) in buttons.enumerated() {
      let added = alert.addButton(withTitle: String(localized: button))
      guard index == destructive else { continue }
      added.hasDestructiveAction = true
      // Return must not delete anything.
      added.keyEquivalent = ""
    }
    alert.addButton(withTitle: String(localized: "Cancel")).keyEquivalent = "\u{1B}"
    return alert
  }

  /// The index of the clicked button, nil for Cancel.
  @MainActor
  func ask() -> Int? {
    NSApp.activate()
    let index = alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
    return buttons.indices.contains(index) ? index : nil
  }
}

/// Everything that asks before it happens.
enum Questions {
  static var moveToApplications: Question {
    Question(
      title: "Put BeamMac into Applications?",
      text: "You opened it from the downloaded disk image. In Applications it stays on your Mac and can update itself. An older BeamMac there is replaced; your game, mods and saves stay.",
      buttons: ["Move and Open"])
  }

  static var quitGame: Question {
    Question(
      title: "Quit BeamNG.drive?", text: "Your current drive ends. Anything you have not saved in the game is lost.",
      buttons: ["Quit Game"], destructive: 0)
  }

  static var uninstall: Question {
    Question(
      title: "Remove BeamNG.drive, Steam and Windows support?",
      text:
        "This deletes the game, its saves, your mods and settings from this Mac. Saves in Steam’s cloud stay there, and so does a Steam library on another disk.",
      buttons: ["Back Up Saves First…", "Remove Everything"], destructive: 1)
  }

  static func move(to path: String) -> Question {
    Question(
      title: "Move the game to “\(path)”?",
      text:
        "BeamMac closes Steam and copies everything. The old files are deleted once the copy is complete. This can take a while.",
      buttons: ["Move"])
  }

  static var quitWhileMoving: Question {
    Question(
      title: "Your game is still being moved",
      text: "If you quit now, delete the unfinished copy in the new place. Your game stays in the old one.",
      buttons: ["Quit Anyway"], destructive: 0)
  }

  static var goBack: Question {
    Question(
      title: "Go back to the previous Wine and DXMT?",
      text:
        "Do this if the game stopped working after an update. BeamMac then offers the update again, and you can take it any time.",
      buttons: ["Go Back"])
  }

  static var restore: Question {
    Question(
      title: "Restore this backup?",
      text:
        "It replaces your current saves, cars and settings. BeamMac keeps the current ones in the folder “replaced”.",
      buttons: ["Restore"])
  }
}

@MainActor
enum Ask {
  static func tell(_ title: LocalizedStringResource, _ text: LocalizedStringResource) {
    let alert = NSAlert(title, text)
    NSApp.activate()
    alert.runModal()
  }

  static func tell(_ title: LocalizedStringResource, _ error: any Error) {
    tell(title, "\(error.localizedDescription)")
  }
}

extension NSAlert {
  fileprivate convenience init(_ title: LocalizedStringResource, _ text: LocalizedStringResource) {
    self.init()
    messageText = String(localized: title)
    informativeText = String(localized: text)
    // The system's icon follows the Dock's setting, not the look chosen in BeamMac.
    let isDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    icon = NSImage(named: isDark ? "IconDark" : "IconLight")
  }
}
