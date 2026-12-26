import AppKit
import Observation
import Sparkle

/// New versions of BeamMac. Wine and DXMT belong to a version of the app and
/// come with it; BeamMP looks for its own updates.
///
/// Sparkle installs updates when the build carries the public key they are
/// signed with. Without one the app only reads GitHub's latest release and
/// links to it.
@MainActor
@Observable
final class UpdateService: NSObject {
  enum Status: Equatable {
    case unknown
    case checking
    case current
    case available(version: String, page: URL)
    case failed
  }

  enum Channel: String, CaseIterable, Identifiable {
    case stable, beta
    var id: String { rawValue }

    /// Nil stands for the feed in Info.plist, which GitHub's latest release holds.
    /// A pre-release is never the latest one, so the beta feed has a fixed place
    /// that every release overwrites, stable ones included.
    var feed: String? {
      switch self {
      case .stable: nil
      case .beta: "https://github.com/jx-grxf/BeamMac/releases/download/update-feed/appcast.xml"
      }
    }

    /// Whoever runs a beta stays on that channel unless they choose otherwise.
    static func initial(saved: String?, version: String) -> Channel {
      saved.flatMap(Channel.init) ?? (version.contains("-") ? .beta : .stable)
    }
  }

  /// What the update window shows.
  enum Step: Equatable {
    case checking
    case current
    case found
    case downloading(received: Int64, total: Int64)
    case preparing(Double)
    case waiting
    case installing
    case failed(String)
  }

  struct Offer: Equatable {
    var version: String
    var notes: String
    var size: Int64
    var page: URL
  }

  private(set) var status: Status = .unknown
  private(set) var step: Step = .checking
  private(set) var offer: Offer?
  private(set) var lastCheck: Date?
  /// Set by the model; an update never interrupts a drive or a setup.
  @ObservationIgnored var isBlocked: () -> Bool = { false }
  @ObservationIgnored private var updater: SPUUpdater?
  @ObservationIgnored private var window: UpdateWindow?
  @ObservationIgnored private var answer: ((SPUUserUpdateChoice) -> Void)?
  @ObservationIgnored private var cancel: (() -> Void)?
  /// The settings show the result of a check themselves.
  @ObservationIgnored private var showsEveryStep = true

  var checksAutomatically = UserDefaults.standard.object(forKey: "checksForUpdates") as? Bool ?? true {
    didSet {
      UserDefaults.standard.set(checksAutomatically, forKey: "checksForUpdates")
      updater?.automaticallyChecksForUpdates = checksAutomatically
    }
  }

  var channel = Channel.initial(saved: UserDefaults.standard.string(forKey: "updateChannel"), version: UpdateService.version) {
    didSet {
      guard channel != oldValue else { return }
      UserDefaults.standard.set(channel.rawValue, forKey: "updateChannel")
      status = .unknown
      updater?.resetUpdateCycle()
      check()
    }
  }

  static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
  static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"

  var installsUpdates: Bool { updater != nil }

  func start() {
    let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
    if !key.isEmpty {
      let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: self)
      updater.automaticallyChecksForUpdates = checksAutomatically
      if (try? updater.start()) != nil {
        self.updater = updater
        lastCheck = updater.lastUpdateCheckDate
      }
    }
    guard checksAutomatically else { return }
    Task {
      // The first look at Steam tells whether a game is already running.
      try? await Task.sleep(for: .seconds(4))
      guard !isBlocked() else { return }
      if let updater {
        if !updater.sessionInProgress { updater.checkForUpdatesInBackground() }
      } else {
        await checkGitHub()
      }
    }
  }

  /// From the menu: the window opens at once and shows the result.
  func act() {
    showsEveryStep = true
    if let updater {
      updater.checkForUpdates()
    } else if case .available(_, let page) = status {
      NSWorkspace.shared.open(page)
    } else {
      Task { await checkGitHub() }
    }
  }

  /// From the settings: the window only opens for a new version.
  func check() {
    if let updater {
      showsEveryStep = false
      updater.checkForUpdates()
    } else {
      Task { await checkGitHub() }
    }
  }

  // MARK: Answers from the window

  func install() {
    // Sparkle asks again once the update is unpacked; one click is enough.
    reply(.install)
  }

  func skip() {
    reply(.skip)
    status = .current
    window?.close()
  }

  /// Also what closing the window means. During the last step there is nothing to cancel.
  func later() {
    cancel?()
    cancel = nil
    reply(.dismiss)
    window?.close()
  }

  private func reply(_ choice: SPUUserUpdateChoice) {
    let answer = answer
    self.answer = nil
    answer?(choice)
  }

  private func show(_ step: Step) {
    self.step = step
    if window == nil { window = UpdateWindow(service: self) }
    window?.present()
  }

  // MARK: Builds without a key

  private func checkGitHub() async {
    guard status != .checking else { return }
    status = .checking
    var request = URLRequest(url: URL(string: "https://api.github.com/repos/jx-grxf/BeamMac/releases/latest")!)
    request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
    request.timeoutInterval = 15
    guard let (data, response) = try? await URLSession.shared.data(for: request),
      (response as? HTTPURLResponse)?.statusCode == 200,
      let release = try? Self.decoder.decode(Release.self, from: data)
    else {
      status = .failed
      return
    }
    lastCheck = .now
    let isNewer = Self.isNewer(release.tagName, than: Self.version)
    status = isNewer ? .available(version: release.version, page: release.htmlUrl) : .current
  }

  struct Release: Decodable {
    var tagName: String
    var htmlUrl: URL
    var version: String { tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName }
  }

  static var decoder: JSONDecoder {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return decoder
  }

  /// Compares numbers, so 0.10 comes after 0.9.
  nonisolated static func isNewer(_ tag: String, than installed: String) -> Bool {
    let numbers = { (text: String) in
      text.drop { !$0.isNumber }.split(separator: "-")[0].split(separator: ".").map { Int($0) ?? 0 }
    }
    guard tag.contains(where: \.isNumber), installed.contains(where: \.isNumber) else { return false }
    let (new, old) = (numbers(tag), numbers(installed))
    for index in 0..<max(new.count, old.count) {
      let a = index < new.count ? new[index] : 0
      let b = index < old.count ? old[index] : 0
      if a != b { return a > b }
    }
    return false
  }

  #if DEBUG
    func setSample(_ status: Status) { self.status = status }

    func setSample(step: Step, offer: Offer?) {
      self.step = step
      self.offer = offer
    }
  #endif
}

// MARK: Sparkle's questions and progress

extension UpdateService: SPUUserDriver {
  func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
    reply(SUUpdatePermissionResponse(automaticUpdateChecks: checksAutomatically, sendSystemProfile: false))
  }

  func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
    status = .checking
    cancel = cancellation
    if showsEveryStep { show(.checking) }
  }

  func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
    cancel = nil
    answer = reply
    let page = item.infoURL ?? ProjectLink.releases
    offer = Offer(
      version: item.displayVersionString, notes: item.itemDescription ?? "", size: Int64(item.contentLength), page: page)
    status = .available(version: item.displayVersionString, page: page)
    show(.found)
  }

  func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
  func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}

  func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
    cancel = nil
    status = .current
    if showsEveryStep { show(.current) }
    acknowledgement()
  }

  func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
    cancel = nil
    // A failed download keeps the offer; only a failed check has no result.
    if case .available = status {
      show(.failed(error.localizedDescription))
    } else {
      status = .failed
      if showsEveryStep { show(.failed(error.localizedDescription)) }
    }
    acknowledgement()
  }

  func showDownloadInitiated(cancellation: @escaping () -> Void) {
    cancel = cancellation
    show(.downloading(received: 0, total: offer?.size ?? 0))
  }

  func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
    step = .downloading(received: 0, total: Int64(expectedContentLength))
  }

  func showDownloadDidReceiveData(ofLength length: UInt64) {
    guard case .downloading(let received, let total) = step else { return }
    let now = received + Int64(length)
    step = .downloading(received: now, total: max(total, now))
  }

  func showDownloadDidStartExtractingUpdate() {
    cancel = nil
    step = .preparing(0)
  }

  func showExtractionReceivedProgress(_ progress: Double) { step = .preparing(progress) }

  func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
    step = isBlocked() ? .waiting : .installing
    reply(.install)
  }

  func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
    step = .installing
  }

  func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) { acknowledgement() }

  func showUpdateInFocus() { window?.present() }

  func dismissUpdateInstallation() {
    answer = nil
    cancel = nil
    // The last two states are for reading and stay until somebody closes them.
    switch step {
    case .current, .failed: break
    default: window?.close()
    }
  }
}

extension UpdateService: SPUUpdaterDelegate {
  nonisolated func feedURLString(for updater: SPUUpdater) -> String? {
    MainActor.assumeIsolated { channel.feed }
  }

  nonisolated func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
    let isBlocked = MainActor.assumeIsolated { self.isBlocked() }
    if isBlocked, updateCheck != .updates { throw CocoaError(.userCancelled) }
  }

  nonisolated func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) {
    MainActor.assumeIsolated { status = .current }
  }

  nonisolated func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
    MainActor.assumeIsolated {
      lastCheck = self.updater?.lastUpdateCheckDate
      if status == .checking { status = .unknown }
    }
  }

  /// Installing quits BeamMac, which must not happen in the middle of a setup.
  nonisolated func updater(
    _ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem, untilInvokingBlock installHandler: @escaping () -> Void
  ) -> Bool {
    let install = UncheckedBox(installHandler)
    return MainActor.assumeIsolated {
      guard self.isBlocked() else { return false }
      Task { @MainActor in
        while self.isBlocked() { try? await Task.sleep(for: .seconds(5)) }
        install.value()
      }
      return true
    }
  }
}

private struct UncheckedBox<Value>: @unchecked Sendable {
  let value: Value
  init(_ value: Value) { self.value = value }
}
