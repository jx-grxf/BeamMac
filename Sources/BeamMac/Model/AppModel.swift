import AppKit
import Observation

@MainActor
@Observable
final class AppModel {
  private(set) var home: BeamMacHome? = BeamMacHome.resolve()
  let settings = LaunchSettings()
  let game = GameSettings()
  let runner = ScriptRunner()
  let mods = ModLibrary()
  let controllers = ControllerMonitor()

  /// What Steam is doing. Everything the views show about it derives from this.
  private(set) var steam = SteamStatus()
  var steamRunning: Bool { steam.state != .off }
  var gameRunning: Bool { steam.state == .running }
  var launcherRunning: Bool { steam.state == .launcher }
  var beammpRunning: Bool { steam.beammpRunning }
  var steamBootstrapping: Bool { steam.state == .updating }
  /// Set while Steam prepares the game, with or without a script waiting for it.
  var launchStarted: Date? { steam.state == .launching ? .now : nil }
  private(set) var engineInstalled = false
  private(set) var steamInstalled = false
  private(set) var gameInstalled = false
  private(set) var lowPowerMode = false
  private(set) var shaderCacheSize: Int64 = 0
  /// A BeamNG download or install Steam is running.
  private(set) var transfer: GameTransfer?
  private(set) var steamLoggedIn = false
  private(set) var rosettaInstalled = FileManager.default.fileExists(atPath: AppModel.rosettaRuntime)
  private(set) var freeSpace: Int64?
  var onboardingSkipped = UserDefaults.standard.bool(forKey: "onboardingSkipped") {
    didSet { UserDefaults.standard.set(onboardingSkipped, forKey: "onboardingSkipped") }
  }

  nonisolated static let rosettaRuntime = "/Library/Apple/usr/libexec/oah/libRosettaRuntime"
  /// The game alone is about 55 GB; the rest covers Wine, Steam and updates.
  static let requiredSpace: Int64 = 70_000_000_000

  /// Steam needs about a minute under Wine before it can start the game.
  var prestartSteam = UserDefaults.standard.object(forKey: "prestartSteam") as? Bool ?? true {
    didSet { UserDefaults.standard.set(prestartSteam, forKey: "prestartSteam") }
  }

  var showOnboarding: Bool { !onboardingSkipped && !(isSetUp && gameInstalled) }
  private var cacheMeasured: Date?

  var isSetUp: Bool { engineInstalled && steamInstalled }

  /// The disk with Wine and the game is not connected.
  private(set) var diskMissing = false

  private var polling: Task<Void, Never>?
  /// Starts of Steam without anyone waiting for them, until it is up.
  private var backgroundStarts = 0
  private static let maxBackgroundStarts = 3
  private var awake: (any NSObjectProtocol)?

  func startPolling() {
    guard polling == nil else { return }
    controllers.start()
    NotificationCenter.default.addObserver(
      forName: NSApplication.willTerminateNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.stopSteamOnQuit() }
    }
    polling = Task { [weak self] in
      await self?.refresh()
      await self?.startSteamInBackground()
      while !Task.isCancelled {
        await self?.refresh()
        await self?.superviseBackgroundStart()
        try? await Task.sleep(for: .seconds(self?.gameRunning == true ? 5 : 3))
      }
    }
  }

  func refresh() async {
    lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
    guard let home else { return }
    let measureCache = cacheMeasured.map { -$0.timeIntervalSinceNow > 30 } ?? true
    let last = steam
    let state = await Task.detached {
      let steam = SteamStatus.read(home: home, last: last)
      return (
        steam: steam,
        transfer: steam.map { $0.state != .off } == true ? SteamManifest.transfer(at: home.appManifest) : nil,
        diskMissing: home.diskMissing,
        engine: home.engineInstalled,
        steamInstalled: home.steamInstalled,
        gameInstalled: home.gameInstalled,
        loggedIn: home.steamLoggedIn,
        rosetta: FileManager.default.fileExists(atPath: AppModel.rosettaRuntime),
        freeSpace: home.freeSpace,
        cache: measureCache ? home.shaderCache.directorySize() : nil
      )
    }.value
    if let latest = state.steam {
      // Steam's windows open behind BeamMac, where a login or a question about
      // the cloud looks like a start that hangs.
      if latest.state.needsUser, latest.state != steam.state { bringSteamForward(latest) }
      steam = latest
    }
    transfer = state.transfer
    keepAwake(transfer.map { !$0.paused } == true)
    diskMissing = state.diskMissing
    engineInstalled = state.engine
    steamInstalled = state.steamInstalled
    gameInstalled = state.gameInstalled
    steamLoggedIn = state.loggedIn && steam.state != .login
    rosettaInstalled = state.rosetta
    freeSpace = state.freeSpace
    if let cache = state.cache {
      shaderCacheSize = cache
      cacheMeasured = .now
    }
  }

  /// Same as drive, with the BeamMP launcher started first.
  func driveOnline() async {
    await drive(multiplayer: true)
  }

  /// Opens BeamNG's own launcher with its renderer choice and safe mode, for a
  /// game that does not start. Restarts Steam, and so does the next normal start.
  func driveWithLauncher() async {
    await drive(launcher: true)
  }

  func drive(multiplayer: Bool = false, launcher: Bool = false) async {
    guard let home else { return }
    do {
      try settings.writeDXMTConfig(to: home.dxmtConfig)
    } catch {
      runner.report("DXMT-Einstellungen konnten nicht gespeichert werden: \(error.localizedDescription)")
      return
    }
    do {
      try game.write(to: home.userFolder(), gameDirectory: home.gameDirectory, launch: settings)
    } catch {
      let file = gameSettingsFile(home)
      if FileManager.default.fileExists(atPath: file.path) {
        runner.fail(.settingsUnreadable, "BeamNG's settings.json cannot be read.", ["path": file.path])
      } else {
        runner.report("Spiel-Einstellungen konnten nicht gespeichert werden: \(error.localizedDescription)")
      }
      return
    }
    // Returns once the game runs, or with the reason why it does not.
    let arguments = settings.arguments + (multiplayer ? ["--multiplayer"] : []) + (launcher ? ["--launcher"] : [])
    let title = multiplayer ? "BeamNG mit BeamMP wird gestartet" : "BeamNG wird gestartet"
    await runner.run(title, script: home.script("beamng"), arguments: arguments, home: home.root)
    await refresh()
  }

  private func gameSettingsFile(_ home: BeamMacHome) -> URL {
    home.userFolder().appending(path: "settings/settings.json")
  }

  /// Puts a settings.json that no longer parses aside; BeamNG writes a new one.
  func resetGameSettings() {
    guard let home else { return }
    let file = gameSettingsFile(home)
    let stamp = Date.now.formatted(.iso8601.dateSeparator(.omitted).timeSeparator(.omitted))
    do {
      try FileManager.default.moveItem(at: file, to: file.deletingLastPathComponent().appending(path: "settings-\(stamp).broken.json"))
      runner.clearFailure()
    } catch {
      runner.report(error.localizedDescription)
    }
  }

  /// Windows of Wine programs have no bundle id, so find the process that has
  /// one on screen.
  private func bringSteamForward(_ status: SteamStatus) {
    let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    let owners = Set(windows.compactMap { $0[kCGWindowOwnerPID as String] as? pid_t })
    for pid in status.windowOwners where owners.contains(pid) {
      guard let app = NSRunningApplication(processIdentifier: pid) else { continue }
      // Since macOS 14 the active app has to hand over the front.
      NSApp.yieldActivation(to: app)
      app.activate(from: .current)
    }
  }

  /// For a button next to "Steam is waiting for you".
  func showSteamWindow() { bringSteamForward(steam) }

  /// A 55 GB download should not stop because nobody touches the Mac.
  private func keepAwake(_ on: Bool) {
    if on, awake == nil {
      awake = ProcessInfo.processInfo.beginActivity(options: .idleSystemSleepDisabled, reason: "Steam downloads BeamNG")
    } else if !on, let activity = awake {
      ProcessInfo.processInfo.endActivity(activity)
      awake = nil
    }
  }

  /// Steam would otherwise keep running without a window or a Dock icon. A
  /// download, a client update and the game go on without BeamMac.
  private func stopSteamOnQuit() {
    // A script may still be waiting for the login; bin/stop ends it as well.
    guard let home, transfer == nil else { return }
    switch steam.state {
    case .starting, .login, .ready, .stuck: runner.launch(script: home.script("stop"), home: home.root)
    default: break
    }
  }

  private func startSteamInBackground() async {
    guard prestartSteam, isSetUp, gameInstalled, !steamRunning else { return }
    await backgroundStart()
  }

  /// Nobody waits for the background start, so a Steam that hangs or does not
  /// come back from its own update is started again here.
  private func superviseBackgroundStart() async {
    guard backgroundStarts > 0 else { return }
    switch steam.state {
    case .off, .stuck: if backgroundStarts < Self.maxBackgroundStarts { await backgroundStart() }
    case .starting, .updating, .stopping: break
    default: backgroundStarts = 0
    }
  }

  private func backgroundStart() async {
    guard let home, !runner.isBusy else { return }
    backgroundStarts += 1
    try? settings.writeDXMTConfig(to: home.dxmtConfig)
    await runner.run("Steam startet im Hintergrund", script: home.script("beamng"), arguments: settings.arguments + ["--background"], home: home.root)
    await refresh()
  }

  func openSteam() async {
    guard let home else { return }
    try? settings.writeDXMTConfig(to: home.dxmtConfig)
    await runner.run("Steam wird gestartet", script: home.script("beamng"), arguments: settings.arguments + ["--steam-only"], home: home.root)
    await refresh()
  }

  /// Steam skips its own update check at startup (see lib/common.sh); this
  /// restarts it once with the check on.
  func updateSteam() async {
    guard let home else { return }
    await runner.run("Steam wird aktualisiert", script: home.script("beamng"), arguments: settings.arguments + ["--steam-only", "--update-steam"], home: home.root)
    await refresh()
  }

  /// Steam shows its own install dialog and asks for the library once.
  func installGame() async {
    guard let home else { return }
    await runner.run("BeamNG wird installiert", script: home.script("beamng"), arguments: settings.arguments + ["--install-game"], home: home.root)
    await refresh()
  }

  /// softwareupdate needs an administrator; macOS asks for the password itself.
  func installRosetta() async {
    let script = "do shell script \"/usr/sbin/softwareupdate --install-rosetta --agree-to-license\" with administrator privileges"
    let ok = await Task.detached {
      let process = Process()
      process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
      process.arguments = ["-e", script]
      guard (try? process.run()) != nil else { return false }
      process.waitUntilExit()
      return process.terminationStatus == 0
    }.value
    if !ok { runner.report("Rosetta wurde nicht installiert.") }
    await refresh()
  }

  func stopAll() async {
    guard let home else { return }
    backgroundStarts = 0
    await runner.run("Wird beendet", script: home.script("stop"), home: home.root)
    await refresh()
  }

  /// Continues where the last run stopped, and repairs or updates the engine.
  /// Ends Steam first; with the game running it fails with `.setupGameRunning`.
  func runSetup() async {
    guard let home else { return }
    await runner.run("Setup läuft", script: home.script("setup"), home: home.root)
    await refresh()
  }

  /// Ends the setup or start that is running. Steam stays as it is.
  func cancel() {
    guard let home else { return }
    runner.cancel(home: home)
  }

  /// Removes Wine and the downloads, with <everything> also Steam, BeamNG, mods
  /// and saves. Ask first: the script does not.
  func uninstall(everything: Bool) async {
    guard let home else { return }
    backgroundStarts = 0
    let ok = await runner.run(
      "Wird entfernt", script: home.script("uninstall"), arguments: [everything ? "--all" : "--engine"], home: home.root)
    if ok && everything { onboardingSkipped = false }
    await refresh()
  }

  func installedSize() async -> Int64 {
    guard let home else { return 0 }
    return await Task.detached { home.root.directorySize() }.value
  }

  func openWineConfiguration() async {
    guard let home else { return }
    runner.launch(script: home.script("wine"), arguments: ["winecfg"], home: home.root)
  }

  func clearShaderCache() async {
    guard let home else { return }
    try? FileManager.default.removeItem(at: home.shaderCache)
    cacheMeasured = nil
    await refresh()
  }

  /// The game alone needs 60 GB or more, so the library may live on another disk.
  func chooseDataRoot() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.message = "Ordner für Wine, Steam und BeamNG auswählen"
    guard panel.runModal() == .OK, let url = panel.url, let current = home else { return }
    let root = BeamMacHome.dataRoot(in: url)
    UserDefaults.standard.set(root.path, forKey: "dataRoot")
    home = BeamMacHome(scripts: current.scripts, root: root)
    Task { await refresh() }
  }

  func reveal(_ url: URL) {
    NSWorkspace.shared.activateFileViewerSelecting([url])
  }
}
