import SwiftUI
import UniformTypeIdentifiers

struct ModsPlace: View {
  @Environment(AppModel.self) private var model
  @State private var selection = Set<Mod.ID>()
  @State private var isImporting = false

  /// The game keeps its own list while it runs and writes over ours.
  private var isLocked: Bool { model.steam.state == .running }

  var body: some View {
    let library = model.mods
    Group {
      if library.folder == nil {
        ContentUnavailableView {
          Label("No mods folder yet", systemImage: "shippingbox")
        } description: {
          Text("BeamNG creates it at the first start. Your mods show up here afterwards.")
        }
      } else if library.mods.isEmpty {
        ContentUnavailableView {
          Label("No mods", systemImage: "shippingbox")
        } description: {
          Text("Drop ZIP files here. Mods from the game’s own browser show up as well.")
        } actions: {
          Button("Add Mod…") { isImporting = true }
        }
      } else {
        list(library)
      }
    }
    .fileImporter(isPresented: $isImporting, allowedContentTypes: [.zip], allowsMultipleSelection: true) { result in
      guard let home = model.home, case .success(let urls) = result else { return }
      Task { await library.add(urls, home: home) }
    }
    .task { await model.reloadMods() }
  }

  private func list(_ library: ModLibrary) -> some View {
    List(selection: $selection) {
      Section {
        ForEach(library.mods) { mod in
          ModRow(mod: mod, isLocked: isLocked) { set([mod], on: $0) }
            .contextMenu { menu(for: targets(of: mod)) }
        }
      } header: {
        header(library)
      } footer: {
        if let error = library.lastError {
          Label { Text(error) } icon: { Image(systemName: "exclamationmark.triangle.fill") }
            .foregroundStyle(.orange)
        } else if isLocked {
          Text("Quit the game to turn mods on or off.").foregroundStyle(.secondary)
        }
      }
    }
    .onDeleteCommand { trash(library.mods.filter { selection.contains($0.id) }) }
  }

  private func header(_ library: ModLibrary) -> some View {
    HStack(spacing: Theme.s2) {
      Text("\(library.mods.count) mods, \(Situation.bytes(library.totalSize))")
        .monospacedDigit()
      Spacer()
      Menu {
        Button("Turn On All") { set(library.mods, on: true) }.disabled(isLocked)
        Button("Turn Off All") { set(library.mods, on: false) }.disabled(isLocked)
        Divider()
        Button("Show in Finder") { if let folder = library.folder { model.reveal(folder) } }
        Button("Reload") { Task { await model.reloadMods() } }
      } label: {
        Text("All Mods")
      }
      .fixedSize()
      Button { isImporting = true } label: { Label("Add Mod…", systemImage: "plus") }
    }
    .padding(.vertical, Theme.s1)
  }

  @ViewBuilder
  private func menu(for mods: [Mod]) -> some View {
    Button("Turn On") { set(mods, on: true) }.disabled(isLocked)
    Button("Turn Off") { set(mods, on: false) }.disabled(isLocked)
    Divider()
    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(mods.map(\.url)) }
    Button("Move to Trash", role: .destructive) { trash(mods) }
  }

  /// A right click inside the selection means all of it, as in Finder.
  private func targets(of mod: Mod) -> [Mod] {
    selection.contains(mod.id) ? model.mods.mods.filter { selection.contains($0.id) } : [mod]
  }

  private func set(_ mods: [Mod], on isOn: Bool) {
    guard let home = model.home else { return }
    Task { await model.mods.setOn(isOn, mods, home: home) }
  }

  private func trash(_ mods: [Mod]) {
    guard let home = model.home, !mods.isEmpty else { return }
    selection.subtract(mods.map(\.id))
    Task { await model.mods.trash(mods, home: home) }
  }
}

private struct ModRow: View {
  let mod: Mod
  let isLocked: Bool
  let set: @MainActor @Sendable (Bool) -> Void

  var body: some View {
    Toggle(isOn: Binding(get: { mod.isOn }, set: set)) {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: mod.name)
          if mod.isDamaged {
            Label("The ZIP file is damaged. Download it again.", systemImage: "exclamationmark.triangle.fill")
              .font(.callout)
              .foregroundStyle(.orange)
          } else if mod.isFromGame {
            Text("From the game’s mod browser").font(.callout).foregroundStyle(.secondary)
          }
        }
        Spacer()
        Text(Situation.bytes(mod.size))
          .font(.callout)
          .monospacedDigit()
          .foregroundStyle(.secondary)
      }
    }
    .toggleStyle(.switch)
    .controlSize(.small)
    .disabled(isLocked)
    .padding(.vertical, Theme.s1)
  }
}
