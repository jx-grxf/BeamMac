import SwiftUI

struct ControllersPlace: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var monitor = model.controllers
    if monitor.controllers.isEmpty {
      ContentUnavailableView {
        Label("No controller connected", systemImage: "gamecontroller")
      } description: {
        Text("Put your PlayStation or Xbox controller into pairing mode and pick it in the Bluetooth settings.")
      } actions: {
        Button("Open Bluetooth Settings") {
          if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
            NSWorkspace.shared.open(url)
          }
        }
      }
    } else {
      Form {
        Section {
          ForEach(monitor.controllers) { ControllerRow(controller: $0) }
          if monitor.controllers.contains(where: \.hasLight) {
            ColorPicker(selection: $monitor.lightColor, supportsOpacity: false) {
              Text("Light bar")
              Text("BeamMac sets this color whenever the controller connects.")
            }
          }
        } footer: {
          Text("Works in the game without setup. You can change the buttons in the game’s options.")
            .foregroundStyle(.secondary)
        }
        Section("Try it") { InputTest(input: monitor.input) }
        Section("Steering wheels") {
          Text("Nobody has tested wheels with BeamMac yet. Expect no force feedback.")
            .foregroundStyle(.secondary)
        }
      }
      .formStyle(.grouped)
    }
  }
}

private struct ControllerRow: View {
  let controller: ControllerInfo

  var body: some View {
    LabeledContent {
      if let battery = controller.battery {
        Label {
          Text(Double(battery), format: .percent.precision(.fractionLength(0)))
        } icon: {
          Image(systemName: controller.charging ? "battery.100.bolt" : symbol(battery))
        }
        .monospacedDigit()
        .foregroundStyle(battery < 0.2 && !controller.charging ? .orange : .secondary)
      }
    } label: {
      Label(controller.name, systemImage: controller.isPlayStation ? "playstation.logo" : "gamecontroller.fill")
    }
  }

  private func symbol(_ level: Float) -> String {
    switch level {
    case ..<0.2: "battery.0"
    case ..<0.45: "battery.25"
    case ..<0.7: "battery.50"
    case ..<0.9: "battery.75"
    default: "battery.100"
    }
  }
}

private struct InputTest: View {
  let input: ControllerInput

  var body: some View {
    HStack(spacing: Theme.s5) {
      stick("Left", input.leftStick)
      stick("Right", input.rightStick)
      trigger("L2", input.leftTrigger)
      trigger("R2", input.rightTrigger)
      VStack(alignment: .leading, spacing: Theme.s1) {
        Text("Buttons")
          .font(.caption)
          .foregroundStyle(.secondary)
        Text(verbatim: input.pressed.isEmpty ? "–" : input.pressed.joined(separator: " "))
          .monospaced()
          .lineLimit(2)
      }
      Spacer(minLength: 0)
    }
    .padding(.vertical, Theme.s2)
    .accessibilityElement(children: .combine)
  }

  private func stick(_ title: LocalizedStringResource, _ position: CGPoint) -> some View {
    let size: CGFloat = 64
    return VStack(spacing: Theme.s1) {
      ZStack {
        Circle().strokeBorder(.secondary.opacity(0.4), lineWidth: 1)
        Circle()
          .fill(.tint)
          .frame(width: 12, height: 12)
          .offset(x: position.x * (size / 2 - 6), y: -position.y * (size / 2 - 6))
      }
      .frame(width: size, height: size)
      Text(title).font(.caption).foregroundStyle(.secondary)
    }
  }

  private func trigger(_ title: String, _ value: Float) -> some View {
    VStack(spacing: Theme.s1) {
      ZStack(alignment: .bottom) {
        RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(.secondary.opacity(0.4), lineWidth: 1)
        RoundedRectangle(cornerRadius: 4, style: .continuous)
          .fill(.tint)
          .frame(height: 64 * CGFloat(value))
      }
      .frame(width: 18, height: 64)
      Text(verbatim: title).font(.caption).foregroundStyle(.secondary)
    }
  }
}
