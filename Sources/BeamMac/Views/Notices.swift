import SwiftUI

/// What went wrong and why, or what the reader needs to know before clicking.
struct NoticeView: View {
  let notice: Notice

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Theme.s2) {
      if notice.isProblem {
        Image(systemName: "exclamationmark.triangle.fill")
          .foregroundStyle(.orange)
          .font(.title3)
      }
      VStack(alignment: .leading, spacing: Theme.s1) {
        Text(notice.title).font(.title3.weight(.semibold))
        Text(notice.text)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

/// Marks what is not finished yet.
struct Badge: View {
  let text: Text

  var body: some View {
    text
      .font(.caption.weight(.medium))
      .foregroundStyle(.secondary)
      .padding(.horizontal, 6)
      .padding(.vertical, 2)
      .background(.primary.opacity(0.09), in: .capsule)
      .fixedSize()
  }
}

/// Next to the button while it starts the game with DirectX 12.
struct GraphicsBadge: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    if model.showsBeta { Badge(text: Text(verbatim: "\(model.graphics.title) Beta")) }
  }
}

/// Next to every failure: the report, the log and, where it helps, one more way out.
struct FailureActions: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openWindow) private var openWindow

  var body: some View {
    // German needs a second line in the small window.
    ViewThatFits(in: .horizontal) {
      HStack {
        fixes
        report
      }
      VStack(alignment: .leading, spacing: Theme.s2) {
        HStack { fixes }
        HStack { report }
      }
    }
  }

  @ViewBuilder
  private var fixes: some View {
    if case .yourTurn(.driveWithDX11) = model.situation.turn {
      Button("Try Again") { model.perform(.drive) }
    }
    if model.runner.failure?.error == .launchGameExited, let home = model.home {
      // Broken mods are the usual reason for a game that closes right away.
      let active = model.mods.mods.filter(\.isOn)
      if !active.isEmpty {
        Button("Turn Off All Mods") { Task { await model.mods.setOn(false, active, home: home) } }
      }
    }
  }

  @ViewBuilder
  private var report: some View {
    CopyReportButton()
    Button("Show Log") { openWindow(id: "log") }
      .buttonStyle(.link)
  }
}

struct CopyReportButton: View {
  @Environment(AppModel.self) private var model
  @State private var copied = false

  var body: some View {
    Button {
      model.copyReport()
      copied = true
      Task {
        try? await Task.sleep(for: .seconds(2))
        copied = false
      }
    } label: {
      // Both labels keep the button's width while the text changes.
      ZStack {
        Label("Copy Report", systemImage: "doc.on.doc").opacity(copied ? 0 : 1)
        Label("Copied", systemImage: "checkmark").opacity(copied ? 1 : 0)
      }
    }
    .help(Text("Versions, settings and the last messages, without your name or Steam account."))
    .accessibilityLabel(copied ? Text("Copied") : Text("Copy Report"))
  }
}

/// Things worth knowing before a drive that do not stop it.
struct Hints: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    if case .available(let version, _) = model.updates.status, model.stage == .ready {
      HintRow(
        symbol: "arrow.down.app", title: "BeamMac \(version) is here", text: "Your game, mods and saves stay as they are."
      ) {
        Button { model.updates.act() } label: {
          model.updates.installsUpdates ? Text("Install…") : Text("Download")
        }
      }
    }
    if model.steam.engineOutdated && model.stage == .ready {
      HintRow(
        symbol: "arrow.down.circle", title: "New Windows support is ready",
        text: "This version of BeamMac brings a newer Wine or DXMT."
      ) {
        Button("Update") { Task { await model.runSetup() } }
      }
    }
    if model.lowPowerMode {
      HintRow(
        symbol: "bolt.slash", title: "Low Power Mode is on",
        text: "macOS slows the game down. You can turn it off in System Settings under Battery."
      ) { EmptyView() }
    }
  }
}

private struct HintRow<Action: View>: View {
  let symbol: String
  let title: LocalizedStringResource
  let text: LocalizedStringResource
  @ViewBuilder var action: Action

  var body: some View {
    Box {
      HStack(spacing: Theme.s3) {
        Image(systemName: symbol).font(.title3).foregroundStyle(.secondary).frame(width: 20)
        VStack(alignment: .leading, spacing: 2) {
          Text(title).font(.body.weight(.medium))
          Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        action
      }
      .padding(Theme.s3)
    }
  }
}

struct LogView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    let lines = model.runner.lines
    ScrollView {
      Text(lines.isEmpty ? String(localized: "Nothing to show yet.") : lines.joined(separator: "\n"))
        .font(.callout.monospaced())
        .foregroundStyle(lines.isEmpty ? .secondary : .primary)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.s3)
    }
    .defaultScrollAnchor(.bottom)
    .frame(minWidth: 480, minHeight: 240)
    .toolbar {
      ToolbarItem {
        if let home = model.home {
          Button { model.reveal(home.logs.appending(path: "steam.log")) } label: {
            Label("Show Steam Log in Finder", systemImage: "folder")
          }
          .help(Text("Show Steam Log in Finder"))
        }
      }
      ToolbarItem { CopyReportButton() }
    }
  }
}
