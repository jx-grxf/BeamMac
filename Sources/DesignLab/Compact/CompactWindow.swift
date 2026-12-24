import SwiftUI

/// Direction A: one small window. Above the button is what you need to know,
/// below it is what you can choose. Setup uses the same window.
struct CompactWindow: View {
  @Environment(LabModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.showSettings) private var showSettings
  @State private var showsMods = false

  var body: some View {
    VStack(spacing: Theme.s5) {
      // A failed step explains itself in its own row.
      if let notice = model.notice, model.stage != .downloadStopped {
        HStack(spacing: Theme.s4) {
          if model.stage == .welcome { AppIcon(size: 72) }
          NoticeView(notice: notice)
        }
      }
      VStack(spacing: Theme.s3) {
        DriveSlab()
        if model.stage == .launchFailed { problemActions }
      }
      if model.stage.isSetup {
        SetupList()
      } else {
        LookList()
          .disabled(model.stage == .starting)
        footer
      }
    }
    .padding(Theme.s5)
    .frame(width: 480)
    .fixedSize(horizontal: false, vertical: true)
    .animation(reduceMotion ? nil : Theme.expand, value: model.stage)
    .navigationTitle(Text(verbatim: "BeamMac"))
    .toolbarBackground(.hidden, for: .windowToolbar)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button { showSettings?() } label: { Label("Settings", systemImage: "gearshape") }
      }
    }
  }

  private var problemActions: some View {
    HStack {
      CopyReportButton()
      Spacer()
      Button("Show Log") {}
        .buttonStyle(.link)
    }
  }

  private var footer: some View {
    HStack(spacing: Theme.s4) {
      Label {
        Text("\(model.controllerName), \(model.controllerBattery.formatted(.percent))")
      } icon: {
        Image(systemName: "gamecontroller.fill")
      }
      .foregroundStyle(.secondary)
      Spacer()
      Button { showsMods = true } label: {
        Label("\(model.mods.count) mods", systemImage: "shippingbox")
      }
      .popover(isPresented: $showsMods, arrowEdge: .bottom) { ModsPopover() }
      Toggle(isOn: Bindable(model).multiplayer) {
        Label("Online", systemImage: "person.2.fill")
      }
      .toggleStyle(.button)
      .help(Text("Play on multiplayer servers with BeamMP"))
    }
    .font(.callout)
  }
}

private struct LookList: View {
  @Environment(LabModel.self) private var model

  var body: some View {
    VStack(alignment: .leading, spacing: Theme.s2) {
      Text("How should it look?")
        .font(.headline)
        .padding(.leading, Theme.s1)
      Box {
        ForEach(Look.allCases) { look in
          LookRow(look: look, isSelected: model.look == look) { model.look = look }
          if look != Look.allCases.last { Divider().padding(.leading, 44) }
        }
      }
      Text("Estimated for your \(model.macName) with \(model.chip). Busy maps and mods can be slower.")
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, Theme.s1)
    }
  }
}

private struct LookRow: View {
  let look: Look
  let isSelected: Bool
  let select: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: select) {
      HStack(alignment: .firstTextBaseline, spacing: Theme.s3) {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
          .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
          .font(.title3)
          .frame(width: 20)
        VStack(alignment: .leading, spacing: 2) {
          HStack(alignment: .firstTextBaseline) {
            Text(look.title).font(.body.weight(.medium))
            Spacer()
            Text("Up to \(look.frameLimit) fps")
              .foregroundStyle(.secondary)
              .monospacedDigit()
          }
          Text(look.summary).foregroundStyle(.secondary)
          Text(look.estimate).foregroundStyle(.secondary)
        }
        .font(.callout)
      }
      .padding(.horizontal, Theme.s3)
      .padding(.vertical, Theme.s3)
      .contentShape(.rect)
      .background(hovering ? Theme.hoverFill : AnyShapeStyle(.clear))
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

private struct SetupList: View {
  @Environment(LabModel.self) private var model

  var body: some View {
    VStack(alignment: .leading, spacing: Theme.s2) {
      Box {
        ForEach(SetupStep.allCases) { step in
          row(step)
          if step != SetupStep.allCases.last { Divider().padding(.leading, 44) }
        }
      }
      Box { LocationRow() }
      if model.stage == .welcome || model.stage == .gameMissing {
        Link("Buy the game on Steam", destination: URL(string: "https://store.steampowered.com/app/284160/")!)
          .font(.callout)
          .padding(.leading, Theme.s1)
      }
    }
  }

  private func row(_ step: SetupStep) -> some View {
    let progress = step.progress(in: model.stage)
    return HStack(alignment: .firstTextBaseline, spacing: Theme.s3) {
      StepMark(step: step, progress: progress)
      VStack(alignment: .leading, spacing: 2) {
        Text(step.title).font(.body.weight(.medium))
        if progress == .failed, let notice = model.notice {
          Text(notice.text)
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
          HStack {
            CopyReportButton()
            Button("Show Log") {}.buttonStyle(.link)
          }
          .padding(.top, Theme.s1)
        } else if progress != .done {
          Text(step.caption)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(Theme.s3)
    .accessibilityElement(children: progress == .failed ? .contain : .combine)
  }
}

struct StepMark: View {
  let step: SetupStep
  let progress: SetupStep.Progress

  var body: some View {
    Group {
      switch progress {
      case .done:
        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
          .accessibilityLabel(Text("Done"))
      case .failed:
        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
          .accessibilityLabel(Text("Stopped"))
      case .current:
        Image(systemName: "\(step.rawValue + 1).circle.fill").foregroundStyle(.primary)
      case .waiting:
        Image(systemName: "\(step.rawValue + 1).circle").foregroundStyle(.secondary)
      }
    }
    .font(.title3)
    .frame(width: 20)
  }
}

private struct ModsPopover: View {
  @Environment(LabModel.self) private var model

  var body: some View {
    @Bindable var model = model
    VStack(alignment: .leading, spacing: Theme.s3) {
      ForEach($model.mods) { $mod in ModRow(mod: $mod) }
      Divider()
      HStack {
        Text("Drop ZIP files on the window to add mods.")
          .font(.caption)
          .foregroundStyle(.secondary)
        Spacer()
        Button("Show in Finder") {}
      }
    }
    .padding(Theme.s4)
    .frame(width: 360)
  }
}

/// One page of the settings in direction A: the classic toolbar tabs of a small
/// Mac app, as a Settings scene draws them. The window follows each page's height.
struct CompactSettingsPage: View {
  let page: SettingsPage
  /// Shows long pages without scrolling, for pictures.
  var fullHeight = false

  var body: some View {
    page.content.frame(width: 580, height: fullHeight ? 1000 : height)
  }

  /// Grouped forms scroll and report no height of their own.
  private var height: CGFloat {
    switch page {
    case .general: 420
    case .picture: 330
    case .driving: 420
    case .storage: 480
    case .advanced, .about: 640
    }
  }
}
