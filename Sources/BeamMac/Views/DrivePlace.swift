import SwiftUI

/// The profiles side by side, so the difference is visible before driving.
struct DrivePlace: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Theme.s5) {
        if let notice = model.notice {
          Box {
            VStack(alignment: .leading, spacing: Theme.s3) {
              NoticeView(notice: notice)
              if notice.isProblem { FailureActions() }
            }
            .padding(Theme.s4)
          }
        }
        Hints()
        VStack(alignment: .leading, spacing: Theme.s1) {
          Text("How should it look?").font(.title2.weight(.semibold))
          Text("Pick one. You can change it before every drive.").foregroundStyle(.secondary)
        }
        ProfileTable()
          .disabled(model.stage == .starting)
        if model.game.profile == .custom {
          Text("You use your own values right now. Picking a column replaces them.")
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        Box {
          Toggle(isOn: Bindable(model).multiplayer) {
            VStack(alignment: .leading, spacing: 2) {
              Text("Play online with BeamMP")
              Text("Drive starts the BeamMP launcher first, so you can join multiplayer servers.")
                .font(.callout)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
          }
          .toggleStyle(.switch)
          .padding(Theme.s4)
        }
      }
      .padding(Theme.s5)
      .frame(maxWidth: 800)
      .frame(maxWidth: .infinity)
    }
  }
}

/// One table, one column per profile. A click anywhere in a column picks it.
private struct ProfileTable: View {
  @Environment(AppModel.self) private var model
  @State private var hovered: Profile?

  private static let labels: [LocalizedStringResource] = [
    "Graphics", "Mirrors", "Reflections", "Traffic", "Frame rate",
  ]
  private static let headHeight: CGFloat = 52
  private static let rowHeight: CGFloat = 34

  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 0) {
        Color.clear.frame(height: Self.headHeight)
        ForEach(Self.labels.indices, id: \.self) { index in
          Text(Self.labels[index]).frame(height: Self.rowHeight)
        }
      }
      .foregroundStyle(.secondary)
      .padding(.leading, Theme.s4)
      .frame(width: 130, alignment: .leading)
      .accessibilityHidden(true)
      ForEach(Profile.presets) { column($0) }
    }
    .font(.callout)
    .overlay(alignment: .top) { lines }
    .padding(Theme.s1)
    .background(Theme.boxFill, in: .rect(cornerRadius: Theme.boxRadius, style: .continuous))
  }

  private func column(_ profile: Profile) -> some View {
    let isSelected = model.game.profile == profile
    let shape = RoundedRectangle(cornerRadius: Theme.boxRadius - Theme.s1, style: .continuous)
    let values = values(profile)
    return Button { model.game.apply(profile, launch: model.settings) } label: {
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: Theme.s2) {
          Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
          Text(profile.title).fontWeight(.semibold)
        }
        .font(.title3)
        .frame(height: Self.headHeight)
        ForEach(values.indices, id: \.self) { index in
          Text(values[index]).monospacedDigit().frame(height: Self.rowHeight)
        }
      }
      .padding(.horizontal, Theme.s3)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        isSelected ? AnyShapeStyle(.tint.opacity(0.12)) : hovered == profile ? Theme.hoverFill : AnyShapeStyle(.clear),
        in: shape)
      .contentShape(shape)
    }
    .buttonStyle(.plain)
    .onHover { hovered = $0 ? profile : nil }
    // Without the row labels the bare values say nothing.
    .accessibilityLabel(Text(profile.title))
    .accessibilityValue(Text(profile.summary))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private var lines: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: Self.headHeight)
      ForEach(Self.labels.indices, id: \.self) { _ in
        Divider().frame(height: Self.rowHeight, alignment: .top)
      }
    }
    .padding(.horizontal, Theme.s3)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  private func values(_ profile: Profile) -> [LocalizedStringResource] {
    guard let preset = profile.preset(refreshRate: GameSettings.refreshRate) else { return [] }
    return [
      preset.quality.title, answer(preset.mirrors), answer(preset.reflections), traffic(preset),
      "Up to \(preset.frameLimit) fps",
    ]
  }

  // Written as statements: the compiler skips the second branch of a ternary in
  // an array when it collects strings for the catalog.
  private func answer(_ value: Bool) -> LocalizedStringResource {
    if value { return "Yes" }
    return "No"
  }

  private func traffic(_ preset: GamePreset) -> LocalizedStringResource {
    if preset.trafficOnLoad { return "\(preset.trafficCars) cars" }
    return "None"
  }
}
