import AppKit
import SwiftUI

// Runs the drafts with sample data.
//   DesignLab                       opens both directions, states are in the State menu
//   DesignLab --shots <directory>   writes one picture per screen and quits
//   --only ready-dark,about-light   limits the pictures by the end of their names
//   --variant <name>                adds a suffix to the file names
//   --classic                       draws the macOS 14 and 15 version
let app = NSApplication.shared
let delegate = LabDelegate()
app.delegate = delegate
app.run()
