import SwiftUI

/// Setup in direction B: one question per page, like the assistant of a new Mac.
struct SetupGuide: View {
  @Environment(LabModel.self) private var model

  var body: some View {
    VStack(spacing: Theme.s6) {
      route
      Spacer(minLength: 0)
      page
        .frame(maxWidth: 520)
      Spacer(minLength: 0)
    }
    .padding(.top, Theme.s6)
    .padding(.horizontal, Theme.s6)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var route: some View {
    HStack(spacing: Theme.s3) {
      ForEach(SetupStep.allCases) { step in
        let progress = step.progress(in: model.stage)
        HStack(spacing: 6) {
          StepMark(step: step, progress: progress)
          Text(step.shortTitle)
            .foregroundStyle(progress == .waiting ? .secondary : .primary)
        }
        if step != SetupStep.allCases.last {
          Rectangle().fill(.quaternary).frame(width: 36, height: 1)
        }
      }
    }
    .font(.callout)
  }

  @ViewBuilder
  private var page: some View {
    VStack(spacing: Theme.s5) {
      VStack(spacing: Theme.s2) {
        if let symbol {
          Image(systemName: symbol)
            .font(.system(size: 44, weight: .regular))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(model.notice?.isProblem == true ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            .frame(height: 60)
        } else {
          AppIcon(size: 96)
        }
        Text(title).font(.largeTitle.weight(.semibold))
        Text(text)
          .font(.title3)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }
      facts
    }
  }

  /// None shows the app icon.
  private var symbol: String? {
    switch model.stage {
    case .steamLogin: "person.crop.circle.badge.checkmark"
    case .gameMissing, .downloading: "arrow.down.circle"
    case .downloadStopped: "wifi.exclamationmark"
    case .lowSpace: "externaldrive.badge.exclamationmark"
    default: nil
    }
  }

  private var title: LocalizedStringResource {
    switch model.stage {
    case .installing: "Getting your Mac ready"
    case .gameMissing: "Now the game itself"
    case .downloading: "BeamNG.drive is on its way"
    default: model.notice?.title ?? "Drive BeamNG on your Mac"
    }
  }

  private var text: LocalizedStringResource {
    switch model.stage {
    case .installing: "This takes a few minutes. Steam opens afterwards, and you log in there."
    case .gameMissing: "Steam downloads it to this Mac. You need to own BeamNG.drive there."
    case .downloading: "You can keep using your Mac. BeamMac tells you when you can drive."
    default: model.notice?.text ?? ""
    }
  }

  @ViewBuilder
  private var facts: some View {
    switch model.stage {
    case .downloadStopped:
      CopyReportButton().controlSize(.large)
    case .lowSpace:
      Box { LocationRow() }
    case .welcome, .installing:
      Box {
        fact("shippingbox", "Steam and Windows support", "About 265 MB")
        Divider().padding(.leading, 44)
        fact("car", "BeamNG.drive, from your Steam account", "About 55 GB")
        Divider().padding(.leading, 44)
        LocationRow()
      }
      Text("Everything lands in one folder. You can move or remove it later in Settings.")
        .font(.caption)
        .foregroundStyle(.secondary)
    case .steamLogin:
      Box { fact("lock", "Your password goes to Steam, not to BeamMac.", nil) }
    case .gameMissing:
      Box { LocationRow() }
      Link("Buy the game on Steam", destination: URL(string: "https://store.steampowered.com/app/284160/")!)
    default: EmptyView()
    }
  }

  private func fact(_ symbol: String, _ title: LocalizedStringResource, _ value: LocalizedStringResource?) -> some View {
    HStack(spacing: Theme.s3) {
      Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 20)
      Text(title)
      Spacer(minLength: Theme.s3)
      if let value { Text(value).foregroundStyle(.secondary).monospacedDigit() }
    }
    .padding(Theme.s3)
  }
}

extension SetupStep {
  var shortTitle: LocalizedStringResource {
    switch self {
    case .install: "Windows support"
    case .login: "Steam login"
    case .game: "Game"
    }
  }
}
