import SwiftUI

/// The three looks side by side, so the difference is visible before driving.
struct DrivePlace: View {
  @Environment(LabModel.self) private var model

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Theme.s5) {
        if let notice = model.notice {
          NoticeView(notice: notice)
            .padding(Theme.s4)
            .background(Theme.boxFill, in: .rect(cornerRadius: Theme.boxRadius, style: .continuous))
        }
        VStack(alignment: .leading, spacing: Theme.s1) {
          Text("How should it look?").font(.title2.weight(.semibold))
          Text("Pick one. You can change it before every drive.").foregroundStyle(.secondary)
        }
        LookTable()
        .disabled(model.stage == .starting)
        Text("Estimated for your \(model.macName) with \(model.chip). Busy maps and mods can be slower.")
          .font(.caption)
          .foregroundStyle(.secondary)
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

/// One table, one column per look. A click anywhere in a column picks it.
private struct LookTable: View {
  @Environment(LabModel.self) private var model
  @State private var hovered: Look?

  private static let labels: [LocalizedStringResource] = [
    "Graphics", "Mirrors", "Reflections", "Traffic", "Frame rate",
  ]
  private static let headHeight: CGFloat = 52
  private static let rowHeight: CGFloat = 32
  private static let lastHeight: CGFloat = 60

  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 0) {
        Color.clear.frame(height: Self.headHeight)
        ForEach(Self.labels.indices, id: \.self) { index in
          Text(Self.labels[index]).frame(height: Self.rowHeight)
        }
        Text("On your Mac").padding(.top, 10).frame(height: Self.lastHeight, alignment: .top)
      }
      .foregroundStyle(.secondary)
      .padding(.leading, Theme.s4)
      .frame(width: 130, alignment: .leading)
      ForEach(Look.allCases) { look in column(look) }
    }
    .font(.callout)
    .overlay(alignment: .top) { lines }
    .padding(Theme.s1)
    .background(Theme.boxFill, in: .rect(cornerRadius: Theme.boxRadius, style: .continuous))
  }

  private func column(_ look: Look) -> some View {
    let isSelected = model.look == look
    let shape = RoundedRectangle(cornerRadius: Theme.boxRadius - Theme.s1, style: .continuous)
    return Button { model.look = look } label: {
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: Theme.s2) {
          Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
          Text(look.title).fontWeight(.semibold)
        }
        .font(.title3)
        .frame(height: Self.headHeight)
        ForEach(values(look).indices, id: \.self) { index in
          Text(values(look)[index]).monospacedDigit().frame(height: Self.rowHeight)
        }
        Text(look.estimate)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 10)
          .frame(height: Self.lastHeight, alignment: .top)
      }
      .padding(.horizontal, Theme.s3)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        isSelected ? AnyShapeStyle(.tint.opacity(0.12)) : hovered == look ? Theme.hoverFill : AnyShapeStyle(.clear),
        in: shape)
      .contentShape(shape)
    }
    .buttonStyle(.plain)
    .onHover { hovered = $0 ? look : nil }
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private var lines: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: Self.headHeight)
      ForEach(0..<6, id: \.self) { _ in
        Divider().frame(height: Self.rowHeight, alignment: .top)
      }
    }
    .padding(.horizontal, Theme.s3)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  // Written as statements: the compiler skips the second branch of a ternary in
  // an array when it collects strings for the catalog.
  private func answer(_ value: Bool) -> LocalizedStringResource {
    if value { return "Yes" }
    return "No"
  }

  private func values(_ look: Look) -> [LocalizedStringResource] {
    [
      look.graphics, answer(look.hasMirrors), answer(look.hasReflections), look.traffic,
      "Up to \(look.frameLimit) fps",
    ]
  }
}

struct ModsPlace: View {
  @Environment(LabModel.self) private var model

  var body: some View {
    @Bindable var model = model
    List($model.mods) { $mod in
      ModRow(mod: $mod).padding(.vertical, Theme.s1)
    }
    .toolbar {
      ToolbarItem { Button {} label: { Label("Add Mod", systemImage: "plus") } }
    }
  }
}

struct ControllersPlace: View {
  @Environment(LabModel.self) private var model

  var body: some View {
    @Bindable var model = model
    Form {
      Section {
        LabeledContent {
          Text(model.controllerBattery, format: .percent).monospacedDigit()
        } label: {
          Label(model.controllerName, systemImage: "gamecontroller.fill")
        }
        ColorPicker(selection: $model.lightColor, supportsOpacity: false) {
          Text("Light bar")
          Text("BeamMac sets this color whenever the controller connects.")
        }
      } footer: {
        Text("Works in the game without setup. You can change the buttons in the game’s options.")
      }
    }
    .formStyle(.grouped)
  }
}
