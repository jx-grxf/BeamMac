import SwiftUI

/// The optional menu bar item: the state, the same main action and a way back.
struct MenuBarMenu: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openWindow) private var openWindow

  var body: some View {
    let situation = model.situation
    Text(situation.headline)
    switch situation.turn {
    case .yourTurn(let action):
      Button { model.perform(action) } label: { Text(situation.verb) }
    case .working: EmptyView()
    case .running:
      Button("Quit Game…") { model.quitGame() }
    }
    Divider()
    Button("Open BeamMac") {
      openWindow(id: "main")
      NSApp.activate()
    }
    Button("Quit BeamMac") { NSApp.terminate(nil) }
  }
}
