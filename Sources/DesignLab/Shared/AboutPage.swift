import SwiftUI

struct AboutPage: View {
  @Environment(LabModel.self) private var model

  private static let links: [(LocalizedStringResource, String, URL)] = [
    ("Website", "globe", URL(string: "https://johannesgrof.me/projects/beammac")!),
    ("Get Help", "questionmark.circle", URL(string: "https://github.com/jx-grxf/BeamMac/issues")!),
    ("Source Code", "chevron.left.forwardslash.chevron.right", URL(string: "https://github.com/jx-grxf/BeamMac")!),
  ]

  private static let news: [(String, LocalizedStringResource)] = [
    ("bolt", "Drive works right after opening BeamMac, even while Steam is still starting."),
    ("dock.rectangle", "The game has its own name in the Dock and can use Game Mode."),
    ("keyboard", "Turning off W A S D keeps the keys you set up in the game."),
  ]

  private static let credits: [(String, LocalizedStringResource, String)] = [
    ("Wine", "Runs Windows programs on other systems", "LGPL 2.1"),
    ("Sikarugir", "Builds Wine for the Mac", "LGPL 2.1"),
    ("DXMT", "Turns Direct3D 11 into Metal, by 3Shain", "LGPL 2.1"),
    ("BeamMP", "Multiplayer for BeamNG.drive", "AGPL 3.0"),
  ]

  var body: some View {
    Form {
      Section {
        header
          .frame(maxWidth: .infinity)
          .padding(.vertical, Theme.s3)
      }

      Section {
        LabeledContent {
          Button("Check Now") {}
        } label: {
          Text("Everything is up to date")
          Text("BeamMac, Wine, DXMT and BeamMP")
        }
        Toggle(isOn: Bindable(model).automaticUpdates) {
          Text("Update automatically")
          Text("Never while you are driving. If a new version doesn’t start, BeamMac goes back to the last one.")
        }
        .toggleStyle(.switch)
      } header: {
        Text("Updates")
      }

      Section("What’s new") {
        ForEach(Self.news, id: \.0) { symbol, text in
          Label { Text(text) } icon: {
            Image(systemName: symbol).foregroundStyle(.secondary)
          }
        }
      }

      Section {
        ForEach(Self.credits, id: \.0) { name, role, license in
          LabeledContent {
            Text(license)
          } label: {
            Text(verbatim: name)
            Text(role)
          }
        }
      } header: {
        Text("BeamMac builds on")
      } footer: {
        VStack(alignment: .leading, spacing: Theme.s1) {
          Text("BeamMac is an unofficial project, not affiliated with BeamNG GmbH, Valve or Apple. BeamNG.drive® is a trademark of BeamNG GmbH.")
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
        Text("Version \("0.1.1")")
          .foregroundStyle(.secondary)
          .textSelection(.enabled)
      }
      HStack(spacing: Theme.s2) {
        ForEach(Self.links, id: \.1) { title, symbol, url in
          Link(destination: url) { Label { Text(title) } icon: { Image(systemName: symbol) } }
            .quietButton()
        }
      }
      .controlSize(.large)
    }
  }
}
