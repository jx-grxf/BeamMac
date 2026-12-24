import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
  case general, picture, driving, storage, advanced, about

  var id: String { rawValue }

  var title: LocalizedStringResource {
    switch self {
    case .general: "General"
    case .picture: "Picture"
    case .driving: "Driving"
    case .storage: "Storage"
    case .advanced: "Advanced"
    case .about: "About"
    }
  }

  var symbol: String {
    switch self {
    case .general: "gearshape"
    case .picture: "photo"
    case .driving: "steeringwheel"
    case .storage: "internaldrive"
    case .advanced: "wrench.and.screwdriver"
    case .about: "info.circle"
    }
  }

  @MainActor @ViewBuilder
  var content: some View {
    switch self {
    case .general: GeneralPage()
    case .picture: PicturePage()
    case .driving: DrivingPage()
    case .storage: StoragePage()
    case .advanced: AdvancedPage()
    case .about: AboutPage()
    }
  }
}

/// A switch with one sentence about what it changes for the driver.
private struct Switch: View {
  let title: LocalizedStringResource
  let caption: LocalizedStringResource
  @Binding var isOn: Bool

  init(_ title: LocalizedStringResource, _ caption: LocalizedStringResource, isOn: Binding<Bool>) {
    self.title = title
    self.caption = caption
    _isOn = isOn
  }

  var body: some View {
    Toggle(isOn: $isOn) {
      Text(title)
      Text(caption)
    }
    .toggleStyle(.switch)
  }
}

struct GeneralPage: View {
  @Environment(LabModel.self) private var model

  var body: some View {
    @Bindable var model = model
    Form {
      Section {
        LabeledContent {
          Button("Use Recommended") { model.useRecommended() }
            .disabled(model.changedSettings == 0)
        } label: {
          Text("Recommended settings")
          if model.changedSettings == 0 {
            Text("Everything is set up as recommended for your \(model.macName).")
          } else {
            Text("You changed \(model.changedSettings) settings. This sets them back for your \(model.macName).")
          }
        }
      }

      Section {
        Switch(
          "Get Steam ready when BeamMac opens",
          "The game then starts sooner after you click Drive.",
          isOn: $model.openSteamEarly)
        Switch(
          "Play online with BeamMP",
          "Drive starts the BeamMP launcher first, so you can join multiplayer servers.",
          isOn: $model.multiplayer)
      }

      Section {
        Picker(selection: $model.language) {
          ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
        } label: {
          Text("Language")
          Text("Follows your Mac unless you pick one. BeamMac restarts to switch.")
        }
        Switch(
          "Tell me when the game is ready",
          "A notification when the download is done or an update has finished.",
          isOn: $model.notifies)
        Switch(
          "Show in the menu bar",
          "Start and quit the game without opening this window.",
          isOn: $model.menuBar)
      }
    }
    .formStyle(.grouped)
  }
}

struct PicturePage: View {
  @Environment(LabModel.self) private var model

  var body: some View {
    @Bindable var model = model
    Form {
      Section {
        Picker(selection: $model.look) {
          ForEach(Look.allCases) { Text($0.title).tag($0) }
        } label: {
          Text("Look")
          Text(model.look.summary)
        }
        Picker(selection: $model.frameLimit) {
          Text("30 fps").tag(30)
          Text("40 fps").tag(40)
          Text("60 fps").tag(60)
          Text("No limit").tag(0)
        } label: {
          Text("Frame rate limit")
          Text("A limit your Mac can hold looks smoother than a higher one it misses.")
        }
        LabeledContent {
          Slider(value: $model.sharpness, in: 0.33...1) {
            EmptyView()
          } minimumValueLabel: {
            Text("Faster").font(.caption)
          } maximumValueLabel: {
            Text("Sharper").font(.caption)
          }
          .frame(width: 230)
        } label: {
          Text("Sharpness")
          Text("Menus always stay sharp.")
        }
        Picker(selection: $model.displayMode) {
          Text("Borderless").tag(0)
          Text("Full Screen").tag(1)
          Text("Window").tag(2)
        } label: {
          Text("Display")
          Text("Borderless fills the screen and lets you switch apps quickly.")
        }
      }

      Section {
        DisclosureGroup("Effects") {
        Switch("Soft shadows", "Fine shadows where cars touch the road.", isOn: $model.shadows)
        Switch("Darker corners", "Adds depth to gaps and interiors.", isOn: $model.occlusion)
        Switch("Live reflections", "Paint and glass reflect what is around you. Costs a lot of speed.", isOn: $model.reflections)
        Switch("Background blur", "Blurs the distance in menus and photo cameras.", isOn: $model.depthOfField)
        Switch("Motion blur", "Smears fast movement. Hides stutter, softens the picture.", isOn: $model.motionBlur)
        }
      }
    }
    .formStyle(.grouped)
  }
}

struct DrivingPage: View {
  @Environment(LabModel.self) private var model

  var body: some View {
    @Bindable var model = model
    Form {
      Section("Controls") {
        Switch("Drive with W A S D", "The arrow keys keep working.", isOn: $model.wasd)
        LabeledContent {
          Label("Connected", systemImage: "checkmark.circle.fill")
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(.green)
        } label: {
          Text(model.controllerName)
          Text("Battery at \(model.controllerBattery.formatted(.percent)). Works in the game without setup.")
        }
      }

      Section("On the road") {
        Switch("Working mirrors", "Show what is behind you. Draws the scene a second time, so it costs speed.", isOn: $model.mirrors)
        Switch("Traffic from the start", "Otherwise you turn it on in the game’s menu.", isOn: $model.trafficAtStart)
        LabeledContent {
          CountStepper(value: $model.trafficCars, range: 1...20)
        } label: {
          Text("Moving cars")
          Text("Every one is fully simulated. Fewer cars mean more fps.")
        }
        LabeledContent {
          CountStepper(value: $model.parkedCars, range: 0...16)
        } label: {
          Text("Parked cars")
        }
      }
    }
    .formStyle(.grouped)
  }
}

private struct CountStepper: View {
  @Binding var value: Int
  let range: ClosedRange<Int>

  var body: some View {
    Stepper(value: $value, in: range) {
      Text(value, format: .number).monospacedDigit()
    }
    .fixedSize()
  }
}

struct StoragePage: View {
  @Environment(LabModel.self) private var model

  var body: some View {
    Form {
      Section {
        VStack(alignment: .leading, spacing: Theme.s3) {
          UsageBar(parts: model.usage.map(\.size), total: model.usedSpace + model.freeSpace)
          Text("\(LabModel.bytes(model.usedSpace)) used, \(LabModel.bytes(model.freeSpace)) free")
            .font(.callout)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .padding(.vertical, Theme.s1)
        ForEach(model.usage) { part in
          LabeledContent {
            HStack(spacing: Theme.s3) {
              Text(LabModel.bytes(part.size)).monospacedDigit()
              if part.canClear { Button("Clear") {} }
            }
          } label: {
            Text(part.title)
            if let caption = part.caption { Text(caption) }
          }
        }
      }

      Section("Your game") {
        LabeledContent {
          HStack {
            Button("Restore…") {}
            Button("Back Up…") {}
          }
        } label: {
          Text("Saves and settings")
          Text("One file with your saves, cars and key bindings.")
        }
        LabeledContent {
          HStack {
            Button("Show in Finder") {}
            Button("Move…") {}
          }
        } label: {
          Text("Location")
          Text("Move the game to another disk if this one gets full.")
        }
        LabeledContent {
          Button("Uninstall…", role: .destructive) {}
        } label: {
          Text("Remove everything")
          Text("Deletes the game, Steam and Windows support from this Mac.")
        }
      }
    }
    .formStyle(.grouped)
  }
}

/// How the used space splits up, in shades of one color. The rows below name the parts.
private struct UsageBar: View {
  let parts: [Int64]
  let total: Int64

  var body: some View {
    GeometryReader { proxy in
      HStack(spacing: 1.5) {
        ForEach(Array(parts.enumerated()), id: \.offset) { index, size in
          Rectangle()
            .fill(.tint.opacity(1 - Double(index) * 0.22))
            .frame(width: max(2, proxy.size.width * Double(size) / Double(total)))
        }
        Spacer(minLength: 0)
      }
      .background(.quaternary)
      .clipShape(.capsule)
    }
    .frame(height: 12)
    .accessibilityHidden(true)
  }
}

struct AdvancedPage: View {
  @Environment(LabModel.self) private var model

  var body: some View {
    @Bindable var model = model
    Form {
      Section {
        if model.engines.count > 1 {
          Picker(selection: $model.engine) {
            ForEach(model.engines, id: \.self) { Text(verbatim: $0).tag($0) }
          } label: { engineLabel }
        } else {
          LabeledContent { Text(verbatim: model.engine) } label: { engineLabel }
        }
        Switch(
          "Speed improvements",
          "MSync, AVX and a shorter frame queue. Turn off to compare with plain Wine.",
          isOn: $model.optimizations)
        Switch(
          "Quick response",
          "Steering and throttle reach the screen sooner.",
          isOn: $model.lowLatency)
          .disabled(!model.optimizations)
        Picker(selection: $model.upscaler) {
          Text("BeamNG").tag(0)
          Text("MetalFX").tag(1)
          Text("Off").tag(2)
        } label: {
          Text("Upscaling")
          Text("BeamNG keeps text sharp. MetalFX is faster and softer.")
        }
        .disabled(!model.optimizations)
        Picker(selection: $model.translation) {
          Text("DXMT").tag(0)
          Text("D3DMetal").tag(1)
        } label: {
          Text("Graphics translation")
          Text("Turns the game’s Direct3D into Metal. Try D3DMetal if you see picture errors.")
        }
        Switch(
          "Performance overlay",
          "Apple’s Metal HUD shows fps and frame times in the game.",
          isOn: $model.overlay)
      } header: {
        Text("Graphics")
      } footer: {
        Text("Changes here apply at the next start.")
      }

      Section("Repair") {
        action(
          "Repair installation", "Downloads missing parts again. Your game, mods and saves stay.", "Repair")
        action(
          "Go back to the previous version", "Use the Wine and DXMT from before the last update.", "Go Back")
        action(
          "Wine configuration", "Opens winecfg for BeamMac’s Windows folder.", "Open")
      }

      Section("Help") {
        LabeledContent {
          HStack {
            Button("Show Log") {}
            CopyReportButton().labelStyle(.titleOnly)
          }
        } label: {
          Text("Report")
          Text("Versions, settings and the last messages. Nothing from your Steam account.")
        }
      }
    }
    .formStyle(.grouped)
  }

  @ViewBuilder
  private var engineLabel: some View {
    Text("Engine")
    Text("Runs the game’s Intel code on your Mac.")
  }

  private func action(
    _ title: LocalizedStringResource, _ caption: LocalizedStringResource, _ button: LocalizedStringResource
  ) -> some View {
    LabeledContent {
      Button { } label: { Text(button) }
    } label: {
      Text(title)
      Text(caption)
    }
  }
}
