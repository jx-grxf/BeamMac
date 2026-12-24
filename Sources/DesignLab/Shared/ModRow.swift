import SwiftUI

struct ModRow: View {
  @Binding var mod: SampleMod

  var body: some View {
    Toggle(isOn: $mod.isOn) {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: mod.name)
          if mod.isBroken {
            Label("The ZIP file is damaged. Download it again.", systemImage: "exclamationmark.triangle.fill")
              .font(.callout)
              .foregroundStyle(.orange)
          }
        }
        Spacer()
        Text(LabModel.bytes(mod.size))
          .font(.callout)
          .monospacedDigit()
          .foregroundStyle(.secondary)
      }
    }
    .toggleStyle(.switch)
    .controlSize(.small)
  }
}
