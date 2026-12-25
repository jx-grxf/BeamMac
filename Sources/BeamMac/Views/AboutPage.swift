import SwiftUI

struct AboutPage: View {
  @Environment(AppModel.self) private var model

  private struct Credit: Identifiable {
    var name: String
    var role: LocalizedStringResource
    var license: LocalizedStringResource
    var url: URL
    var id: String { name }
  }

  private static let credits = [
    Credit(name: "Wine", role: "Runs Windows programs on other systems", license: "LGPL 2.1", url: URL(string: "https://www.winehq.org")!),
    Credit(name: "Sikarugir", role: "Builds Wine for the Mac", license: "LGPL 2.1", url: URL(string: "https://github.com/Sikarugir-App")!),
    Credit(name: "DXMT", role: "Turns Direct3D 11 into Metal, by Feifan He", license: "LGPL 2.1", url: URL(string: "https://github.com/3Shain/dxmt")!),
    Credit(name: "D3DMetal", role: "Apple’s translation from the Game Porting Toolkit", license: "Apple license", url: URL(string: "https://developer.apple.com/games/game-porting-toolkit/")!),
    Credit(name: "BeamMP", role: "Multiplayer for BeamNG.drive", license: "AGPL 3.0", url: URL(string: "https://github.com/BeamMP/BeamMP-Launcher")!),
    Credit(name: "Sparkle", role: "Installs updates of BeamMac", license: "MIT", url: URL(string: "https://sparkle-project.org")!),
  ]

  var body: some View {
    Form {
      Section {
        header
          .frame(maxWidth: .infinity)
          .padding(.vertical, Theme.s3)
      }
      Section("Updates") { updates }
      Section("What’s new") {
        ForEach(WhatsNew.items, id: \.symbol) { item in
          Label { Text(item.text) } icon: {
            Image(systemName: item.symbol).foregroundStyle(.secondary)
          }
        }
      }
      Section {
        ForEach(Self.credits) { credit in
          LabeledContent {
            Text(credit.license)
          } label: {
            Link(destination: credit.url) { Text(verbatim: credit.name) }
            Text(credit.role)
          }
        }
      } header: {
        Text("BeamMac builds on")
      } footer: {
        VStack(alignment: .leading, spacing: Theme.s1) {
          Text("BeamMac is an unofficial project, not affiliated with BeamNG GmbH, Valve or Apple. BeamNG.drive® is a trademark of BeamNG GmbH.")
          Text("BeamMac itself is open source under the MIT license.")
          Text("Made by Johannes Grof")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.top, Theme.s2)
      }
    }
    .formStyle(.grouped)
  }

  private var header: some View {
    VStack(spacing: Theme.s3) {
      AppIcon(size: 112)
      VStack(spacing: 2) {
        Text(verbatim: "BeamMac").font(.title.weight(.semibold))
        Text("Version \(UpdateService.version)")
          .foregroundStyle(.secondary)
          .textSelection(.enabled)
          .help(Text(verbatim: "Build \(UpdateService.build)"))
      }
      HStack(spacing: Theme.s2) {
        Link(destination: ProjectLink.website) { Label("Website", systemImage: "globe") }.quietButton()
        Link(destination: ProjectLink.help) { Label("Get Help", systemImage: "questionmark.circle") }.quietButton()
        Link(destination: ProjectLink.source) {
          Label("Source Code", systemImage: "chevron.left.forwardslash.chevron.right")
        }
        .quietButton()
      }
      .controlSize(.large)
    }
  }

  @ViewBuilder
  private var updates: some View {
    @Bindable var service = model.updates
    LabeledContent {
      Button { service.act() } label: {
        if case .available = service.status {
          service.installsUpdates ? Text("Install…") : Text("Download")
        } else {
          Text("Check Now")
        }
      }
      .disabled(service.status == .checking)
    } label: {
      Text(verbatim: "BeamMac")
      Text(statusText(service.status))
    }
    LabeledContent {
      if model.steam.engineOutdated {
        Button("Update") { Task { await model.runSetup() } }.disabled(model.isInUse)
      }
    } label: {
      Text("Wine and DXMT")
      if model.steam.engineOutdated {
        Text("This version of BeamMac brings newer ones.")
      } else {
        Text("They come with BeamMac. BeamMP updates itself before you play online.")
      }
    }
    Toggle(isOn: $service.checksAutomatically) {
      Text("Look for updates every day")
      Text("Never while you are driving.")
    }
    .toggleStyle(.switch)
  }

  private func statusText(_ status: UpdateService.Status) -> LocalizedStringResource {
    switch status {
    case .unknown: "Not checked yet."
    case .checking: "Checking…"
    case .current: "You have the newest version."
    case .available(let version, _): "Version \(version) is available."
    case .failed: "GitHub did not answer. Try again later."
    }
  }
}

/// The highlights of this version, updated with every release.
enum WhatsNew {
  struct Item {
    var symbol: String
    var text: LocalizedStringResource
  }

  static let items = [
    Item(symbol: "steeringwheel", text: "A new small window with one button, and a full one for mods and controllers."),
    Item(symbol: "cube.transparent", text: "DirectX 12 can be tried as a beta, in the advanced settings."),
    Item(symbol: "exclamationmark.bubble", text: "When something fails, BeamMac says why and what to do about it."),
    Item(symbol: "externaldrive", text: "You can choose the disk before setup, and move, back up or remove the game later."),
    Item(symbol: "shippingbox", text: "Mods can be turned off without deleting them."),
    Item(symbol: "globe", text: "BeamMac speaks English and German."),
  ]
}
