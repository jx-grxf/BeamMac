import SwiftUI

/// The small view, and the whole setup. Above the button is what you need to
/// know, below it is what you can choose.
struct CompactView: View {
  @Environment(AppModel.self) private var model
  @Environment(Navigation.self) private var navigation
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let stage = model.stage
    VStack(spacing: Theme.s5) {
      if let notice = model.notice, !failsInRow {
        HStack(spacing: Theme.s4) {
          if stage == .welcome { AppIcon(size: 72) }
          NoticeView(notice: notice)
        }
      }
      VStack(spacing: Theme.s3) {
        DriveSlab()
        if hasFailure && !failsInRow {
          FailureActions().frame(maxWidth: .infinity, alignment: .leading)
        }
      }
      if showsSteps {
        SetupList()
      } else {
        Hints()
        ProfileList()
          .disabled(stage == .starting)
        footer
      }
    }
    .padding(Theme.s5)
    .frame(width: 480)
    .fixedSize(horizontal: false, vertical: true)
    .animation(reduceMotion ? nil : Theme.expand, value: stage)
    .navigationTitle(Text(verbatim: "BeamMac"))
    .toolbarBackground(.hidden, for: .windowToolbar)
    .toolbar { WindowToolbar() }
  }

  /// A repair later on runs through `.installing` too; the steps are only for
  /// somebody who has no game yet.
  private var showsSteps: Bool { model.stage.isSetup || (model.stage == .installing && !model.gameInstalled) }

  private var hasFailure: Bool { model.runner.failure != nil && model.stage.showsFailure }

  /// A failed step explains itself in its own row.
  private var failsInRow: Bool { hasFailure && showsSteps }

  private var footer: some View {
    HStack(spacing: Theme.s4) {
      Button { navigation.show(.controllers) } label: {
        Label {
          if let controller = model.controllers.controllers.first {
            if let battery = controller.battery {
              Text("\(controller.name), \(Double(battery).formatted(.percent.precision(.fractionLength(0))))")
            } else {
              Text(verbatim: controller.name)
            }
          } else {
            Text("No controller")
          }
        } icon: {
          Image(systemName: "gamecontroller")
        }
      }
      Button { navigation.show(.mods) } label: {
        Label("\(model.mods.mods.count) mods", systemImage: "shippingbox")
      }
      Spacer()
      Toggle(isOn: Bindable(model).multiplayer) {
        Label("Online", systemImage: "person.2.fill")
      }
      .toggleStyle(.button)
      .help(Text("Play on multiplayer servers with BeamMP"))
    }
    .font(.callout)
  }
}

private struct ProfileList: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    let profiles = model.game.profile == .custom ? Profile.allCases : Profile.presets
    VStack(alignment: .leading, spacing: Theme.s2) {
      Text("How should it look?")
        .font(.headline)
        .padding(.leading, Theme.s1)
      Box {
        ForEach(profiles) { profile in
          ProfileRow(profile: profile, isSelected: model.game.profile == profile) {
            model.game.apply(profile, launch: model.settings)
          }
          if profile != profiles.last { Divider().padding(.leading, 44) }
        }
      }
    }
  }
}

private struct ProfileRow: View {
  @Environment(AppModel.self) private var model
  let profile: Profile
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
            Text(profile.title).font(.body.weight(.medium))
            Spacer()
            if limit > 0 {
              Text("Up to \(limit) fps").foregroundStyle(.secondary).monospacedDigit()
            }
          }
          Text(profile.summary).foregroundStyle(.secondary)
        }
        .font(.callout)
      }
      .padding(Theme.s3)
      .contentShape(.rect)
      .background(hovering ? Theme.hoverFill : AnyShapeStyle(.clear))
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private var limit: Int {
    profile.preset(refreshRate: GameSettings.refreshRate)?.frameLimit ?? model.settings.frameLimit
  }
}

private struct SetupList: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    VStack(alignment: .leading, spacing: Theme.s2) {
      // With the disk gone nobody knows how far the setup got.
      if model.stage != .diskMissing {
        Box {
          ForEach(SetupStep.allCases) { step in
            row(step)
            if step != SetupStep.allCases.last { Divider().padding(.leading, 44) }
          }
        }
      }
      Box { location }
      if [.welcome, .gameMissing, .steamLogin].contains(model.stage) {
        Box {
          if model.stage != .gameMissing {
            missing("No Steam account yet?", "It is free and takes a few minutes.", "Create…", ProjectLink.steamAccount)
            Divider().padding(.leading, 44)
          }
          missing("No BeamNG.drive yet?", "Buy it on Steam with the same account.", "Buy…", ProjectLink.store)
        }
      }
    }
  }

  /// What somebody needs who starts from nothing. Opens in the browser.
  private func missing(
    _ title: LocalizedStringResource, _ text: LocalizedStringResource, _ button: LocalizedStringResource, _ url: URL
  ) -> some View {
    HStack(spacing: Theme.s3) {
      Image(systemName: "questionmark.circle")
        .font(.title3)
        .foregroundStyle(.secondary)
        .frame(width: 20)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.body.weight(.medium))
        Text(text).font(.callout).foregroundStyle(.secondary)
      }
      Spacer(minLength: Theme.s3)
      Button { NSWorkspace.shared.open(url) } label: { Text(button) }
    }
    .padding(Theme.s3)
  }

  private func row(_ step: SetupStep) -> some View {
    let progress = step.progress(model.facts, stage: model.stage)
    return HStack(alignment: .firstTextBaseline, spacing: Theme.s3) {
      StepMark(step: step, progress: progress)
      VStack(alignment: .leading, spacing: 2) {
        Text(step.title).font(.body.weight(.medium))
        if progress == .failed, let notice = model.notice {
          Text(notice.text)
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
          FailureActions().padding(.top, Theme.s1)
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

  /// Where everything goes and how much room is there, before anything is loaded.
  private var location: some View {
    let free = model.freeSpace ?? 0
    return HStack(spacing: Theme.s3) {
      Image(systemName: "internaldrive")
        .font(.title3)
        .foregroundStyle(.secondary)
        .frame(width: 20)
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: model.diskName).font(.body.weight(.medium))
        if model.stage != .diskMissing {
          Text("\(Situation.bytes(free)) free, about 70 GB needed")
            .font(.callout)
            .monospacedDigit()
            .foregroundStyle(model.stage == .lowSpace ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
        }
      }
      Spacer(minLength: Theme.s3)
      if [.welcome, .rosettaMissing, .diskMissing].contains(model.stage) {
        Button("Change…") { model.chooseLocation() }
      }
    }
    .padding(Theme.s3)
  }
}

private struct StepMark: View {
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
