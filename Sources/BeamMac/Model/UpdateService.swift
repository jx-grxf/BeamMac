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

  private(set) var status: Status = .unknown
  private(set) var lastCheck: Date?
  /// Set by the model; an update never interrupts a drive or a setup.
  @ObservationIgnored var isBlocked: () -> Bool = { false }
  @ObservationIgnored private var updater: SPUStandardUpdaterController?

  var checksAutomatically = UserDefaults.standard.object(forKey: "checksForUpdates") as? Bool ?? true {
    didSet {
      UserDefaults.standard.set(checksAutomatically, forKey: "checksForUpdates")
      updater?.updater.automaticallyChecksForUpdates = checksAutomatically
    }
  }

  static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
  static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"

  var installsUpdates: Bool { updater != nil }

  func start() {
    let defaults = UserDefaults.standard
    lastCheck = defaults.object(forKey: "lastUpdateCheck") as? Date
    // Yesterday's answer still counts until the next check.
    if lastCheck != nil, let tag = defaults.string(forKey: "latestRelease"),
      let page = defaults.url(forKey: "latestReleasePage")
    {
      take(Release(tagName: tag, htmlUrl: page))
    }
    let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
    if !key.isEmpty {
      let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
      controller.updater.automaticallyChecksForUpdates = checksAutomatically
      updater = controller
    }
    // The page shows the state either way; only Sparkle installs.
    let isDue = lastCheck.map { -$0.timeIntervalSinceNow > 86_400 } ?? true
    if checksAutomatically && isDue { Task { await check() } }
  }

  /// The button: Sparkle's own window where it can install, else the release page.
  func act() {
    if let updater {
      updater.checkForUpdates(nil)
    } else if case .available(_, let page) = status {
      NSWorkspace.shared.open(page)
    } else {
      Task { await check() }
    }
  }

  func check() async {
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
    let defaults = UserDefaults.standard
    defaults.set(lastCheck, forKey: "lastUpdateCheck")
    defaults.set(release.tagName, forKey: "latestRelease")
    defaults.set(release.htmlUrl, forKey: "latestReleasePage")
    take(release)
  }

  private func take(_ release: Release) {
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
  #endif
}

extension UpdateService: SPUUpdaterDelegate {
  nonisolated func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
    let isBlocked = MainActor.assumeIsolated { self.isBlocked() }
    if isBlocked, updateCheck != .updates { throw CocoaError(.userCancelled) }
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
