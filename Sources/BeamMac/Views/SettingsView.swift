import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
  case general, picture, driving, storage, updates, advanced, about

  var id: String { rawValue }

  var title: LocalizedStringResource {
    switch self {
    case .general: "General"
    case .picture: "Picture"
    case .driving: "Driving"
    case .storage: "Storage"
    case .updates: "Updates"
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
    case .updates: "arrow.down.circle"
    case .advanced: "wrench.and.screwdriver"
    case .about: "info.circle"
    }
  }
}

struct SettingsView: View {
  @Environment(Navigation.self) private var navigation

  var body: some View {
    NavigationSplitView {
      List(SettingsPage.allCases, selection: selection) { page in
        Label { Text(page.title) } icon: { Image(systemName: page.symbol) }.tag(page)
      }
      .navigationSplitViewColumnWidth(200)
      .toolbar(removing: .sidebarToggle)
    } detail: {
      page.navigationTitle(Text(navigation.settingsPage.title))
    }
    .frame(minWidth: 760, maxWidth: .infinity, minHeight: 560, maxHeight: .infinity)
  }

  @ViewBuilder
  private var page: some View {
    switch navigation.settingsPage {
    case .general: GeneralPage()
    case .picture: PicturePage()
    case .driving: DrivingPage()
    case .storage: StoragePage()
    case .updates: UpdatesPage()
    case .advanced: AdvancedPage()
    case .about: AboutPage()
    }
  }

  private var selection: Binding<SettingsPage?> {
    Binding(get: { navigation.settingsPage }, set: { if let new = $0 { navigation.settingsPage = new } })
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

private struct GeneralPage: View {
  @Environment(AppModel.self) private var model
  @Environment(Navigation.self) private var navigation
  @AppStorage("showsMenuBar") private var showsMenuBar = false
  @State private var language = AppLanguage.current

  var body: some View {
    @Bindable var model = model
    @Bindable var navigation = navigation
    let changed = model.changedSettings
    Form {
      Section {
        LabeledContent {
          Button("Use Recommended") { model.useRecommendedSettings() }
            .disabled(changed == 0)
        } label: {
          Text("Recommended settings")
          if changed == 0 {
            Text("Picture, driving and advanced settings are as recommended.")
          } else {
            Text("You changed \(changed) settings. This sets them back.")
          }
        }
      }

      Section {
        Picker(selection: $navigation.startsExpanded) {
          Text("Small window").tag(false)
          Text("Full window").tag(true)
        } label: {
          Text("Open with")
          Text("The small one has everything for driving. Mods and controllers are in the full one.")
        }
        Switch(
          "Get Steam ready when BeamMac opens", "The game then starts sooner after you click Drive.",
          isOn: $model.prestartSteam)
        Switch(
          "Play online with BeamMP",
          "Drive starts the BeamMP launcher first, so you can join multiplayer servers.",
          isOn: $model.multiplayer)
      }

      Section {
        Picker(selection: $navigation.appearance) {
          ForEach(Appearance.allCases) { Text($0.title).tag($0) }
        } label: {
          Text("Appearance")
          Text("Light or dark. System follows your Mac.")
        }
        Picker(selection: $language) {
          Text("System").tag(AppLanguage.system)
          Text(verbatim: "English").tag(AppLanguage.en)
          Text(verbatim: "Deutsch").tag(AppLanguage.de)
        } label: {
          Text("Language")
          Text("Follows your Mac unless you pick one. Changes when BeamMac opens again.")
        }
        .onChange(of: language) { _, new in AppLanguage.current = new }
        Switch(
          "Tell me when the game is ready",
          "A notification when a download is done or Steam needs you.",
          isOn: $model.notifies)
        Switch(
          "Show in the menu bar", "Start and quit the game without opening this window.",
          isOn: $showsMenuBar)
      }
    }
    .formStyle(.grouped)
  }
}

private struct PicturePage: View {
  @Environment(AppModel.self) private var model
  @State private var showsEffects = false

  var body: some View {
    @Bindable var game = model.game
    Form {
      Section {
        Picker(selection: profile) {
          ForEach(game.profile == .custom ? Profile.allCases : Profile.presets) { Text($0.title).tag($0) }
        } label: {
          Text("Look")
          Text(game.profile.summary)
        }
        Picker(selection: $game.quality) {
          ForEach(QualityLevel.allCases) { Text($0.title).tag($0) }
        } label: {
          Text("Graphics")
          Text("Models, roads, light and shadows.")
        }
        Picker(selection: frameLimit) {
          ForEach(LaunchSettings.frameLimits.filter { $0 > 0 }, id: \.self) { Text("\($0) fps").tag($0) }
          Text("No limit").tag(0)
        } label: {
          Text("Frame rate limit")
          Text("A limit your Mac can hold looks smoother than a higher one it misses.")
        }
        LabeledContent {
          Slider(value: $game.renderScale, in: GameSettings.renderScaleRange) {
            Text("Sharpness")
          } minimumValueLabel: {
            Text("Faster").font(.caption).frame(width: 52, alignment: .trailing)
          } maximumValueLabel: {
            Text("Sharper").font(.caption).frame(width: 52, alignment: .leading)
          }
          .labelsHidden()
          .frame(width: 260)
        } label: {
          Text("Sharpness")
          Text("How finely the world is drawn. Menus stay sharp.")
        }
        .disabled(model.settings.effectiveUpscaler != .game)
        LabeledContent {
          Slider(value: $game.grassDensity, in: 0...1, step: 0.25) {
            Text("Grass")
          } minimumValueLabel: {
            Text("Less").font(.caption).frame(width: 52, alignment: .trailing)
          } maximumValueLabel: {
            Text("More").font(.caption).frame(width: 52, alignment: .leading)
          }
          .labelsHidden()
          .frame(width: 260)
        } label: {
          Text("Grass")
          Text("Costs a lot of speed on open maps.")
        }
        Picker(selection: $game.displayMode) {
          ForEach(DisplayMode.allCases) { Text($0.title).tag($0) }
        } label: {
          Text("Display")
          Text("Borderless fills the screen and lets you switch apps quickly. A window reacts a little later, even after the green button.")
        }
      }

      Section {
        DisclosureGroup("Effects", isExpanded: $showsEffects) {
          Switch("Contact shadows", "Fine shadows where cars touch the road.", isOn: $game.screenSpaceShadows)
          Switch("Darker corners", "Adds depth to gaps and interiors.", isOn: $game.ambientOcclusion)
          Switch("Live reflections", "Paint and glass reflect what is around you. Costs a lot of speed.", isOn: $game.reflections)
          Switch("Background blur", "Blurs the distance in menus and photo cameras.", isOn: $game.depthOfField)
          Switch("Motion blur", "Smears fast movement. Hides stutter, softens the picture.", isOn: $game.motionBlur)
        }
      } footer: {
        Text("BeamMac sets these values at every start, so change them here and not in the game.")
          .foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
  }

  private var profile: Binding<Profile> {
    Binding(get: { model.game.profile }, set: { model.game.apply($0, launch: model.settings) })
  }

  private var frameLimit: Binding<Int> {
    Binding(
      get: { model.settings.frameLimit },
      set: {
        model.settings.frameLimit = $0
        model.game.markCustom()
      })
  }
}

private struct DrivingPage: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var game = model.game
    Form {
      Section("Controls") {
        Switch("Drive with W A S D", "The arrow keys keep working.", isOn: $game.wasdSteering)
        Switch("Quick keys", "Throttle and brake react at once, steering turns in sooner. Wheels spin and lock more easily.", isOn: $game.quickKeys)
      }
      Section("On the road") {
        Switch("Working mirrors", "Show what is behind you. Draws the scene a second time, so it costs speed.", isOn: $game.mirrors)
        Switch("Traffic from the start", "Otherwise you turn it on in the game’s menu.", isOn: $game.trafficOnLoad)
        LabeledContent {
          CountStepper(value: $game.trafficCars, range: GameSettings.trafficRange)
        } label: {
          Text("Moving cars")
          Text("Every one is fully simulated. Fewer cars mean more fps.")
        }
        LabeledContent {
          CountStepper(value: $game.parkedCars, range: GameSettings.parkedRange)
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
    HStack(spacing: Theme.s2) {
      Text(value, format: .number).monospacedDigit()
      Stepper(value: $value, in: range) { Text(value, format: .number) }
        .labelsHidden()
    }
  }
}

private struct StoragePage: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    let isBusy = model.isInUse
    Form {
      Section {
        if let usage = model.storage {
          let free = model.freeSpace ?? 0
          VStack(alignment: .leading, spacing: Theme.s3) {
            UsageBar(
              parts: [usage.game, usage.mods, usage.support, usage.shaders, usage.downloads], total: usage.total + free)
            Text("\(Situation.bytes(usage.total)) used, \(Situation.bytes(free)) free")
              .font(.callout)
              .foregroundStyle(.secondary)
              .monospacedDigit()
          }
          .padding(.vertical, Theme.s1)
          LabeledContent { Text(Situation.bytes(usage.game)) } label: { Text(verbatim: "BeamNG.drive") }
          LabeledContent("Mods") { Text(Situation.bytes(usage.mods)) }
          LabeledContent("Steam and Windows support") { Text(Situation.bytes(usage.support)) }
          clearable(
            "Shader cache", "Clearing it helps with picture errors. The next drive stutters at first.", usage.shaders,
            isDisabled: model.steam.state == .running
          ) { await model.clearShaderCache() }
          clearable(
            "Setup files", "Only a repair and the way back to the previous version need them.", usage.downloads,
            isDisabled: isBusy
          ) { await model.clearDownloads() }
        } else {
          HStack(spacing: Theme.s2) {
            ProgressView().controlSize(.small)
            Text("Measuring…").foregroundStyle(.secondary)
          }
        }
      }

      Section("Your game") {
        LabeledContent {
          HStack {
            Button("Restore…") { model.restoreSaves() }
            Button("Back Up…") { model.backUpSaves() }
          }
          .disabled(isBusy || !model.gameInstalled)
        } label: {
          Text("Saves and settings")
          Text("One file with your saves, cars and key bindings. Mods are not in it.")
        }
        LabeledContent {
          HStack {
            Button("Show in Finder") { if let home = model.home { model.reveal(home.data) } }
            Button("Move…") { model.chooseLocation() }.disabled(isBusy)
          }
        } label: {
          Text("Location")
          Text(verbatim: (model.home?.root.path as NSString?)?.abbreviatingWithTildeInPath ?? "")
        }
        LabeledContent {
          Button("Uninstall…", role: .destructive) { model.uninstall() }.disabled(isBusy)
        } label: {
          Text("Remove everything")
          Text("Deletes the game, Steam and Windows support from this Mac.")
        }
      }
    }
    .formStyle(.grouped)
    .task { await model.measureStorage() }
  }

  private func clearable(
    _ title: LocalizedStringResource, _ caption: LocalizedStringResource, _ size: Int64, isDisabled: Bool,
    action: @escaping () async -> Void
  ) -> some View {
    LabeledContent {
      HStack(spacing: Theme.s3) {
        Text(Situation.bytes(size)).monospacedDigit()
        Button("Clear") { Task { await action() } }.disabled(size == 0 || isDisabled)
      }
    } label: {
      Text(title)
      Text(caption)
    }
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
          if size > 0 {
            Rectangle()
              .fill(.tint.opacity(1 - Double(index) * 0.18))
              .frame(width: max(2, proxy.size.width * Double(size) / Double(max(total, 1))))
          }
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

/// Two rows instead of a menu: what DirectX 12 may do has to be readable before
/// somebody picks it.
private struct GraphicsChoice: View {
  @Binding var selection: GraphicsAPI
  let needsDownload: Bool

  var body: some View {
    row(.dx11) {
      Text("Recommended. The way the game has run since the first version.")
    }
    row(.dx12) {
      Text("Sharper textures and newer effects. Little tested so far, the game can crash.")
      if !GraphicsAPI.isDX12Supported {
        Text("Needs macOS \(GraphicsAPI.dx12MacOS) or newer.")
      } else if needsDownload {
        Text("The first start downloads about 100 MB.")
      }
    }
    .disabled(!GraphicsAPI.isDX12Supported)
  }

  private func row(_ api: GraphicsAPI, @ViewBuilder caption: () -> some View) -> some View {
    let isSelected = selection == api
    return Button { selection = api } label: {
      HStack(alignment: .firstTextBaseline, spacing: Theme.s2) {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
          .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
          .font(.title3)
        VStack(alignment: .leading, spacing: 2) {
          HStack(spacing: Theme.s2) {
            Text(verbatim: api.title)
            if api.isBeta { Badge(text: Text(verbatim: "Beta")) }
          }
          VStack(alignment: .leading, spacing: 0) { caption() }
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 0)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

private struct AdvancedPage: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openWindow) private var openWindow

  var body: some View {
    @Bindable var launch = model.settings
    let isBusy = model.isInUse
    Form {
      Section {
        GraphicsChoice(selection: $launch.graphics, needsDownload: model.dx12NeedsDownload)
      } header: {
        Text("Graphics")
      } footer: {
        if launch.graphics == .dx12 {
          Text("Quick response and MetalFX only work with DirectX 11. With DirectX 12 the game scales the picture itself.")
            .foregroundStyle(.secondary)
        }
      }

      Section {
        // A picker once there is a second engine; ARM is in the works.
        LabeledContent {
          Text(verbatim: "Rosetta")
        } label: {
          Text("Engine")
          Text("Runs the game’s Intel code on your Mac.")
        }
        Switch(
          "Speed improvements", "MSync, AVX and a shorter frame queue. Turn off to compare with plain Wine.",
          isOn: $launch.gamePack)
        // Both are DXMT's, which only translates DirectX 11.
        if launch.graphics == .dx11 {
          Switch("Quick response", "Steering and throttle reach the screen sooner.", isOn: $launch.lowLatency)
            .disabled(!launch.gamePack)
          Picker(selection: $launch.upscaler) {
            ForEach(Upscaler.choices) { Text($0.title).tag($0) }
          } label: {
            Text("Upscaling")
            Text(launch.upscaler.caption)
          }
          .disabled(!launch.gamePack)
        }
        Switch(
          "Performance overlay", "Apple’s Metal HUD shows fps and frame times in the game.",
          isOn: $launch.metalHUD)
      } footer: {
        Text("Changes here apply at the next start.").foregroundStyle(.secondary)
      }

      Section("Repair") {
        action("Repair installation", "Downloads missing parts again. Your game, mods and saves stay.", "Repair") {
          Task { await model.runSetup() }
        }
        .disabled(isBusy)
        action("BeamNG’s own launcher", "Has a safe mode and a choice of renderers, for when the game does not start.", "Open") {
          Task { await model.openLauncher() }
        }
        .disabled(isBusy || !model.gameInstalled)
        if model.hasPreviousEngine {
          action("Previous version", "Goes back to the Wine and DXMT from before the last update.", "Go Back…") {
            model.goBackToPreviousEngine()
          }
          .disabled(isBusy)
        }
        action("Wine configuration", "Opens winecfg for BeamMac’s Windows folder.", "Open") {
          model.openWineConfiguration()
        }
        .disabled(isBusy || !model.isSetUp)
      }

      Section("Help") {
        LabeledContent {
          HStack {
            Button("Show Log") { openWindow(id: "log") }
            CopyReportButton().labelStyle(.titleOnly)
          }
        } label: {
          Text("Report")
          Text("Versions, settings and the last messages, without your name or Steam account.")
        }
      }
    }
    .formStyle(.grouped)
  }

  private func action(
    _ title: LocalizedStringResource, _ caption: LocalizedStringResource, _ button: LocalizedStringResource,
    perform: @escaping () -> Void
  ) -> some View {
    LabeledContent {
      Button(action: perform) { Text(button) }
    } label: {
      Text(title)
      Text(caption)
    }
  }
}
