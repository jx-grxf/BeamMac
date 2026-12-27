import AppKit
import Observation
import UniformTypeIdentifiers

@MainActor
@Observable
final class AppModel {
  private(set) var home: BeamMacHome?
  let settings = LaunchSettings()
  let game = GameSettings()
  let runner = ScriptRunner()
  let mods = ModLibrary()
  let controllers = ControllerMonitor()
  let updates = UpdateService()
  let machine = Machine.current

  /// What Steam is doing. Everything the views show about it derives from this.
  private(set) var steam = SteamStatus()
  private(set) var engineInstalled = false
  private(set) var steamInstalled = false
  private(set) var gameInstalled = false
  private(set) var steamLoggedIn = false
  private(set) var lowPowerMode = false
  /// A BeamNG download or install Steam is running.
  private(set) var transfer: GameTransfer?
  private(set) var rosettaInstalled = FileManager.default.fileExists(atPath: AppModel.rosettaRuntime)
  private(set) var freeSpace: Int64?
  /// The disk with Wine and the game is not connected.
  private(set) var diskMissing = false
  private(set) var hasPreviousEngine = false
  private(set) var d3dmetalVersion: String?
  private(set) var dxmtVersion: String?
  private(set) var storage: StorageUsage?
  private(set) var activity: Activity?
  private var failedActivity: Activity?
  /// Until the first look at the disk nothing is known, and the setup would flash up.
  private(set) var isLoaded = false
  /// The first start of a new version repairs what the last one left behind,
  /// and the window waits for it.
  private(set) var isTidying = false
  private static let tidiedKey = "tidiedVersion"
  /// Set for pictures: nothing may replace the sample data with the real files.
  private var isSample = false

  /// Steam needs about a minute under Wine before it can start the game.
  var prestartSteam = UserDefaults.standard.object(forKey: "prestartSteam") as? Bool ?? true {
    didSet { UserDefaults.standard.set(prestartSteam, forKey: "prestartSteam") }
  }
  var multiplayer = UserDefaults.standard.bool(forKey: "multiplayer") {
    didSet { UserDefaults.standard.set(multiplayer, forKey: "multiplayer") }
  }
  var notifies = UserDefaults.standard.object(forKey: "notifies") as? Bool ?? true {
    didSet {
      UserDefaults.standard.set(notifies, forKey: "notifies")
      if notifies { Announcer.requestPermission() }
    }
  }

  nonisolated static let rosettaRuntime = "/Library/Apple/usr/libexec/oah/libRosettaRuntime"

  private var polling: Task<Void, Never>?
  private var moving: Task<Void, any Error>?
  /// Starts of Steam without anyone waiting for them, until it is up.
  private var backgroundStarts = 0
  private static let maxBackgroundStarts = 3
  private var awake: (any NSObjectProtocol)?
  private let announcer = Announcer()
  private var dx12Watch = EarlyExitWatch()

  init(home: BeamMacHome? = BeamMacHome.resolve()) {
    self.home = home
    if !GameSettings.hasStoredProfile { game.apply(machine.suggestedProfile, launch: settings) }
    updates.isBlocked = { [weak self] in self?.isInUse ?? false }
  }

  var isSetUp: Bool { engineInstalled && steamInstalled }

  /// The game runs or files are being written; nothing may interrupt that.
  var isInUse: Bool { steam.state == .running || activity != nil }

  // MARK: State for the views

  var facts: Facts {
    Facts(
      steam: steam, diskMissing: diskMissing, rosetta: rosettaInstalled, isSetUp: isSetUp, gameInstalled: gameInstalled,
      loggedIn: steamLoggedIn, freeSpace: freeSpace, transfer: transfer, activity: activity, progress: runner.progress,
      status: runner.statusMessage, failure: runner.failure, failedActivity: failedActivity,
      graphics: settings.graphics)
  }

  var stage: Stage { Stage(facts) }

  var situation: Situation {
    Situation(facts, stage: stage, profile: game.profile, frameLimit: settings.frameLimit, multiplayer: multiplayer)
  }

  var dx12NeedsDownload: Bool { !GraphicsAPI.runsDX12(d3dmetalVersion) }

  /// What the game runs with, or will at the next start.
  var graphics: GraphicsAPI { stage == .running ? dx12Watch.graphics ?? settings.graphics : settings.graphics }

  /// Said wherever the app shows what the button starts, but not while it
  /// offers DirectX 11.
  var showsBeta: Bool {
    guard graphics.isBeta, [.ready, .starting, .running].contains(stage) else { return false }
    return situation.turn != .yourTurn(.driveWithDX11)
  }

  var notice: Notice? { Notice(facts, stage: stage, diskName: diskName) }

  var diskName: String {
    guard let home else { return "" }
    let parts = home.root.pathComponents
    if parts.count > 2, parts[1] == "Volumes" { return parts[2] }
    return FileManager.default.displayName(atPath: "/")
  }

  // MARK: Settings

  /// Compared with the chosen profile, or the suggested one after own changes.
  var changedSettings: Int {
    let profile = game.profile == .custom ? machine.suggestedProfile : game.profile
    return settings.changedCount + game.changedCount(from: profile, frameLimit: settings.frameLimit)
  }

  func useRecommendedSettings() {
    let profile = game.profile == .custom ? machine.suggestedProfile : game.profile
    settings.useRecommended()
    game.displayMode = .borderless
    game.apply(profile, launch: settings)
  }

  func perform(_ action: MainAction) {
    Task {
      switch action {
      case .lookAgain: await refresh()
      case .installRosetta: await installRosetta()
      case .chooseDisk: chooseLocation()
      case .setUp: await runSetup()
      case .showSteam: showSteamWindow()
      case .openSteam: await openSteam()
      case .installGame: await installGame()
      case .drive: await drive()
      case .driveWithDX11:
        settings.graphics = .dx11
        await drive()
      case .resetGameSettings: resetGameSettings()
      }
    }
  }

  /// Asked before BeamMac quits. A half copy would be left behind.
  func mayQuit() -> Bool {
    guard case .move = activity else { return true }
    return Questions.quitWhileMoving.ask() != nil
  }

  // MARK: Polling

  func startPolling() {
    guard polling == nil else { return }
    controllers.start()
    updates.start()
    NotificationCenter.default.addObserver(
      forName: NSApplication.willTerminateNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.stopSteamOnQuit() }
    }
    polling = Task { [weak self] in
      await self?.refresh()
      await self?.reloadMods()
      var isPrepared = false
      while !Task.isCancelled {
        // After an update or a quick restart the last Steam is still closing.
        if !isPrepared, self?.steam.state != .stopping {
          isPrepared = true
          await self?.tidyUp()
          self?.finishTidying()
          await self?.startSteamInBackground()
        }
        await self?.refresh()
        await self?.superviseBackgroundStart()
        try? await Task.sleep(for: .seconds(self?.steam.state == .running ? 5 : 3))
      }
    }
  }

  func refresh() async {
    lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
    // A move changes the files this looks at.
    if case .move = activity { return announce() }
    guard let home else { return }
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
        previousEngine: EngineArchive(root: home.root).hasPrevious,
        d3dmetal: home.d3dmetalVersion,
        dxmt: home.dxmtVersion
      )
    }.value
    guard home == self.home else { return }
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
    hasPreviousEngine = state.previousEngine
    d3dmetalVersion = state.d3dmetal
    dxmtVersion = state.dxmt
    watchDX12()
    if !isLoaded { beginTidying() }
    isLoaded = true
    announce()
  }

  /// The script is done once the game runs, so only the app sees a game that
  /// closes again before anybody could have driven.
  private func watchDX12() {
    guard dx12Watch.closedEarly(steam.state, graphics: settings.graphics, now: .now) else { return }
    failedActivity = .launch
    runner.fail(.launchGameExited, "BeamNG closed right after it started.")
  }

  private func announce() {
    let stage = stage
    announcer.update(
      stage: stage, situation: situation, failed: stage.showsFailure && runner.failure != nil, notifies: notifies)
  }

  func reloadMods() async {
    guard let home, !isSample else { return }
    await mods.reload(home: home)
  }

  func measureStorage() async {
    guard let home, !isSample else { return }
    storage = await Task.detached { StorageUsage.measure(home) }.value
  }

  // MARK: Steam and the game

  @discardableResult
  private func run(_ activity: Activity, _ title: String, _ script: String, _ arguments: [String] = []) async -> Bool {
    guard let home else { return false }
    self.activity = activity
    // The quiet start of Steam takes a few seconds and must not cost a click.
    while runner.isBusy { try? await Task.sleep(for: .milliseconds(200)) }
    let ok = await runner.run(title, script: home.script(script), arguments: arguments, home: home.root)
    failedActivity = runner.failure == nil ? nil : activity
    self.activity = nil
    await refresh()
    return ok
  }

  func drive() async {
    guard activity == nil, let home else { return }
    do {
      try settings.writeDXMTConfig(to: home.dxmtConfig)
    } catch {
      return Ask.tell("The graphics settings could not be saved", error)
    }
    do {
      try game.write(to: home.userFolder(), gameDirectory: home.gameDirectory, launch: settings)
    } catch {
      let file = gameSettingsFile(home)
      guard FileManager.default.fileExists(atPath: file.path) else {
        return Ask.tell("The game’s settings could not be saved", error)
      }
      failedActivity = .launch
      return runner.fail(.settingsUnreadable, "BeamNG's settings.json cannot be read.", ["path": file.path])
    }
    await launch(settings.arguments + (multiplayer ? ["--multiplayer"] : []))
  }

  /// BeamNG's own launcher with its renderer choice and safe mode. Restarts
  /// Steam, and so does the next normal start.
  func openLauncher() async {
    guard activity == nil else { return }
    await launch(settings.arguments + ["--launcher"])
  }

  /// Returns once the game runs, or with the reason why it does not.
  private func launch(_ arguments: [String]) async {
    await run(.launch, "Start BeamNG.drive", "beamng", arguments)
  }

  private func gameSettingsFile(_ home: BeamMacHome) -> URL {
    home.userFolder().appending(path: "settings/settings.json")
  }

  /// Puts a settings.json that no longer parses aside; BeamNG writes a new one.
  func resetGameSettings() {
    guard let home else { return }
    let file = gameSettingsFile(home)
    let target = file.deletingLastPathComponent().appending(path: "settings-\(Self.stamp()).broken.json")
    do {
      try FileManager.default.moveItem(at: file, to: target)
      runner.clearFailure()
    } catch {
      Ask.tell("The settings could not be reset", error)
    }
  }

  private static func stamp() -> String {
    Date.now.formatted(.iso8601.dateSeparator(.omitted).timeSeparator(.omitted))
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
    case .starting, .login, .ready, .stuck: break
    // The background start is at work, and the last look at Steam was before it.
    case .off where activity == nil && runner.isBusy: break
    default: return
    }
    runner.launch(script: home.script("stop"), home: home.root)
  }

  /// A Steam that lost its wineserver, for example when BeamMac was force-quit,
  /// spins on a full core until somebody ends it.
  private func tidyUp() async {
    guard let home, steamInstalled, steam.state == .off, activity == nil, !runner.isBusy else { return }
    await runner.run("Clean up", script: home.script("steam"), arguments: ["tidy"], home: home.root)
    if activity == nil { runner.clearFailure() }
  }

  private func beginTidying() {
    guard UserDefaults.standard.string(forKey: Self.tidiedKey) != UpdateService.version else { return }
    // Nothing to repair before the setup.
    guard steamInstalled else { return finishTidying() }
    isTidying = true
    Task {
      // A Steam that takes its time to close is no reason to lock the window.
      try? await Task.sleep(for: .seconds(20))
      isTidying = false
    }
  }

  private func finishTidying() {
    UserDefaults.standard.set(UpdateService.version, forKey: Self.tidiedKey)
    guard isTidying else { return }
    Task {
      // Long enough to read; it is usually done at once.
      try? await Task.sleep(for: .seconds(1.5))
      isTidying = false
    }
  }

  private func startSteamInBackground() async {
    guard prestartSteam, isSetUp, gameInstalled, steam.state == .off else { return }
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
    guard let home, activity == nil, !runner.isBusy else { return }
    backgroundStarts += 1
    try? settings.writeDXMTConfig(to: home.dxmtConfig)
    // Not an activity: the button stays ready, and a failure here is no news.
    await runner.run(
      "Start Steam in the background", script: home.script("beamng"), arguments: settings.arguments + ["--background"],
      home: home.root)
    if activity == nil { runner.clearFailure() }
    await refresh()
  }

  func openSteam() async {
    guard activity == nil, let home else { return }
    try? settings.writeDXMTConfig(to: home.dxmtConfig)
    await run(.openSteam, "Open Steam", "beamng", settings.arguments + ["--steam-only"])
  }

  /// Steam shows its own install dialog and asks for the library once.
  func installGame() async {
    guard activity == nil else { return }
    if notifies { Announcer.requestPermission() }
    await run(.installGame, "Install BeamNG.drive", "beamng", settings.arguments + ["--install-game"])
  }

  /// Ends the game after a question: a running drive is lost with it.
  func quitGame() {
    guard Questions.quitGame.ask() != nil else { return }
    Task { await stopSteam() }
  }

  @discardableResult
  func stopSteam() async -> Bool {
    backgroundStarts = 0
    dx12Watch.forget()
    return await run(.stop, "Stop Steam", "stop")
  }

  /// Ends the setup, start or move that is running. Steam stays as it is.
  func cancel() {
    if let moving { return moving.cancel() }
    guard let home else { return }
    runner.cancel(home: home)
  }

  // MARK: Setup

  /// softwareupdate needs an administrator; macOS asks for the password itself.
  private func installRosetta() async {
    guard activity == nil else { return }
    activity = .setup
    let script = "do shell script \"/usr/sbin/softwareupdate --install-rosetta --agree-to-license\" with administrator privileges"
    let ok = await Task.detached {
      let process = Process()
      process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
      process.arguments = ["-e", script]
      guard (try? process.run()) != nil else { return false }
      process.waitUntilExit()
      return process.terminationStatus == 0
    }.value
    activity = nil
    if ok { runner.clearFailure() }
    await refresh()
    if !ok {
      Ask.tell("Rosetta was not installed", "macOS needs your password for it. Check your internet connection and try again.")
    }
  }

  /// Continues where the last run stopped, and repairs or updates the engine.
  /// Ends Steam first; with the game running it fails with `.setupGameRunning`.
  func runSetup() async {
    guard activity == nil, let home else { return }
    let isUpdate = steam.engineOutdated
    if isUpdate {
      // Without a copy the update still goes on; only the way back is missing.
      try? await Task.detached { try EngineArchive(root: home.root).keepCurrent() }.value
    }
    let ok = await run(.setup, "Set up", "setup")
    if ok && !steamLoggedIn { await openSteam() }
  }

  func goBackToPreviousEngine() {
    guard activity == nil, steam.state != .running, let home, Questions.goBack.ask() != nil
    else { return }
    Task {
      guard await stopSteam() else { return }
      activity = .goBack
      do {
        try await Task.detached { try EngineArchive(root: home.root).goBack() }.value
      } catch {
        Ask.tell("The previous version could not be restored", error)
      }
      activity = nil
      await refresh()
    }
  }

  func openWineConfiguration() {
    guard let home else { return }
    runner.launch(script: home.script("wine"), arguments: ["winecfg"], home: home.root)
  }

  // MARK: Files

  /// Picks the place before anything is installed; afterwards it is a move.
  func chooseLocation() {
    guard activity == nil, let current = home else { return }
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.message = String(localized: "Choose a disk or folder for BeamNG.drive. BeamMac creates its own folder there.")
    panel.prompt = String(localized: "Choose")
    guard panel.runModal() == .OK, let url = panel.url else { return }
    let root = BeamMacHome.dataRoot(in: url)
    guard root.standardizedFileURL != current.root.standardizedFileURL else { return }
    if engineInstalled || steamInstalled {
      confirmMove(from: current, to: root)
    } else {
      runner.clearFailure()
      use(root)
      Task { await refresh() }
    }
  }

  private func use(_ root: URL) {
    guard let current = home else { return }
    UserDefaults.standard.set(root.path, forKey: "dataRoot")
    home = BeamMacHome(scripts: current.scripts, root: root)
    storage = nil
  }

  private func confirmMove(from current: BeamMacHome, to root: URL) {
    guard steam.state != .running else {
      return Ask.tell("BeamNG.drive is still running", "Quit the game first, then move it.")
    }
    guard Questions.move(to: root.path(percentEncoded: false)).ask() != nil else { return }
    Task { await move(from: current, to: root) }
  }

  private func move(from current: BeamMacHome, to root: URL) async {
    guard await stopSteam() else { return }
    activity = .move(0)
    let task = Task {
      try await DataMover.move(from: current.root, to: root) { fraction in
        Task { @MainActor in
          if case .move = self.activity { self.activity = .move(fraction) }
        }
      }
    }
    moving = task
    do {
      try await task.value
      use(root)
      await Task.detached { DataMover.removeOld(current.root) }.value
    } catch is CancellationError {
    } catch let failure as DataMover.Failure {
      Ask.tell("The game was not moved", failure.text)
    } catch {
      Ask.tell("The game was not moved", error)
    }
    moving = nil
    activity = nil
    await refresh()
  }

  func backUpSaves() {
    guard let home else { return }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.zip]
    panel.nameFieldStringValue = "BeamNG \(Date.now.formatted(.iso8601.year().month().day())).zip"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    Task {
      do {
        try await Task.detached { try SaveBackup.create(from: home.userFolder(), to: url) }.value
        reveal(url)
      } catch SaveBackup.Failure.nothingToSave {
        Ask.tell("There is nothing to back up yet", "Start the game once. It then creates its saves and settings.")
      } catch {
        Ask.tell("The backup was not created", error)
      }
    }
  }

  func restoreSaves() {
    guard let home else { return }
    guard steam.state != .running else {
      return Ask.tell("BeamNG.drive is still running", "Quit the game first, then restore your backup.")
    }
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.zip]
    guard panel.runModal() == .OK, let url = panel.url, Questions.restore.ask() != nil
    else { return }
    Task {
      let replaced = home.data.appending(path: "replaced/\(Self.stamp())")
      do {
        try await Task.detached { try SaveBackup.restore(url, to: home.userFolder(), replaced: replaced) }.value
        Ask.tell("Your backup is back", "The files it replaced are in “\(replaced.path(percentEncoded: false))”.")
      } catch SaveBackup.Failure.notABackup {
        Ask.tell("This is not a BeamMac backup", "Choose a ZIP file that you created with “Back Up”.")
      } catch {
        Ask.tell("The backup was not restored", error)
      }
    }
  }

  func clearShaderCache() async {
    guard let home, steam.state != .running else { return }
    try? FileManager.default.removeItem(at: home.shaderCache)
    await measureStorage()
  }

  /// The archives setup unpacked. A repair downloads what it needs again.
  func clearDownloads() async {
    guard let home, activity == nil else { return }
    let folder = home.root.appending(path: "downloads")
    for item in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
      try? FileManager.default.removeItem(at: item)
    }
    await measureStorage()
    await refresh()
  }

  /// The script asks nothing, so everything is asked here.
  func uninstall() {
    guard activity == nil else { return }
    guard steam.state != .running else {
      return Ask.tell("BeamNG.drive is still running", "Quit the game first, then remove it.")
    }
    switch Questions.uninstall.ask() {
    case 0: backUpSaves()
    case 1:
      Task {
        backgroundStarts = 0
        if await run(.uninstall, "Remove everything", "uninstall", ["--all"]) {
          storage = nil
          Ask.tell("Everything is removed", "To remove BeamMac too, drag it from Applications to the Trash.")
        }
      }
    default: break
    }
  }

  func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }

  // MARK: Report

  var report: Report {
    Report(
      version: "\(UpdateService.version) (\(UpdateService.build))",
      system: "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
      mac: "\(machine.chip), \(machine.memoryInGB) GB",
      state: "\(stage), Steam \(steam.state.rawValue) \(steam.phase)",
      failure: runner.failure,
      settings: [
        ("profile", game.profile.rawValue), ("graphics", settings.graphics.title + (settings.graphics.isBeta ? " (beta)" : "")),
        ("DXMT", dxmtVersion ?? "none"), ("D3DMetal", d3dmetalVersion ?? "none"),
        ("upscaler", settings.effectiveUpscaler.rawValue), ("frameLimit", "\(settings.frameLimit)"),
        ("gamePack", "\(settings.gamePack)"), ("quality", game.quality.rawValue), ("multiplayer", "\(multiplayer)"),
      ],
      mods: mods.mods.count, log: runner.lines)
  }

  func copyReport() {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(report.text, forType: .string)
  }

  #if DEBUG
    /// Fills the model for pictures. Never together with `startPolling`.
    func setSample(_ facts: Facts, storage: StorageUsage?, hasPreviousEngine: Bool, isTidying: Bool = false) {
      self.isTidying = isTidying
      steam = facts.steam
      diskMissing = facts.diskMissing
      rosettaInstalled = facts.rosetta
      (engineInstalled, steamInstalled) = (facts.isSetUp, facts.isSetUp)
      gameInstalled = facts.gameInstalled
      steamLoggedIn = facts.loggedIn
      freeSpace = facts.freeSpace
      transfer = facts.transfer
      settings.graphics = facts.graphics
      activity = facts.activity
      failedActivity = facts.failedActivity
      runner.setSample(progress: facts.progress, status: facts.status, failure: facts.failure)
      self.storage = storage
      self.hasPreviousEngine = hasPreviousEngine
      isLoaded = true
      isSample = true
    }
  #endif
}

extension DataMover.Failure {
  var text: LocalizedStringResource {
    switch self {
    case .sameFolder: "It is already in this folder."
    case .targetNotEmpty: "There is another BeamMac folder in this place. Choose an empty one."
    case .unsupportedDisk:
      "This disk’s format cannot hold the game’s files. Choose another one, or format it as APFS in Disk Utility, which erases everything on it."
    case .notWritable: "BeamMac may not write there. Choose another folder."
    case .noSpace(let needed, let free):
      "It needs \(Situation.bytes(needed)), and only \(Situation.bytes(free)) are free there."
    case .incomplete: "The copy was not complete, so BeamMac deleted it. Your game is still in the old place."
    case .copy(let reason): "Copying failed, and your game is still in the old place. \(reason)"
    }
  }
}
