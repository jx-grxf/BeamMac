import SwiftUI

/// Opened by the service, which has no view to call openWindow from.
@MainActor
final class UpdateWindow: NSObject, NSWindowDelegate {
  private let window: NSWindow
  private weak var service: UpdateService?

  init(service: UpdateService) {
    self.service = service
    window = NSWindow(contentViewController: NSHostingController(rootView: UpdateView().environment(service)))
    super.init()
    window.styleMask = [.titled, .closable, .fullSizeContentView]
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.title = String(localized: "Software Update")
    window.isMovableByWindowBackground = true
    window.isReleasedWhenClosed = false
    window.delegate = self
  }

  func present() {
    guard !window.isVisible else { return window.makeKeyAndOrderFront(nil) }
    window.center()
    window.makeKeyAndOrderFront(nil)
  }

  func close() { window.orderOut(nil) }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    service?.later()
    return true
  }
}

struct UpdateView: View {
  @Environment(UpdateService.self) private var service

  var body: some View {
    VStack(spacing: 0) {
      header
      if case .found = service.step, let notes = service.offer?.notes, !notes.isEmpty {
        ScrollView {
          ReleaseNotes(text: notes)
            .padding(Theme.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 300)
        .background(Theme.boxFill, in: .rect(cornerRadius: Theme.boxRadius, style: .continuous))
        .padding(.top, Theme.s5)
      }
      footer.padding(.top, Theme.s5)
    }
    .padding(Theme.s6)
    .frame(width: 500)
    .fixedSize()
  }

  private var header: some View {
    HStack(spacing: Theme.s4) {
      AppIcon(size: 72)
      VStack(alignment: .leading, spacing: Theme.s1) {
        Text(title).font(.title2.weight(.semibold))
        Text(caption)
          .foregroundStyle(.secondary)
          .monospacedDigit()
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .combine)
  }

  private var version: String { service.offer?.version ?? "" }

  private var title: LocalizedStringResource {
    switch service.step {
    case .checking: "Looking for updates"
    case .current: "BeamMac is up to date"
    case .found: "BeamMac \(version) is here"
    case .downloading, .preparing, .waiting: "Updating to BeamMac \(version)"
    case .installing: "BeamMac opens again in a moment"
    case .failed: "The update did not work"
    }
  }

  private var caption: LocalizedStringResource {
    switch service.step {
    case .checking: "Asking GitHub for the newest version."
    case .current: "You have version \(UpdateService.version)."
    case .found: "You have \(UpdateService.version). Your game, mods and saves stay as they are."
    case .downloading(let received, let total):
      "\(Situation.bytes(received)) of \(Situation.bytes(total))"
    case .preparing: "Checking the signature and unpacking."
    case .waiting: "Goes on when the game is closed."
    case .installing: "Replacing the app."
    case .failed(let reason): "\(reason)"
    }
  }

  @ViewBuilder
  private var footer: some View {
    switch service.step {
    case .checking:
      progress(nil)
    case .current:
      HStack {
        Spacer()
        Button("Done") { service.later() }.keyboardShortcut(.defaultAction)
      }
      .controlSize(.large)
    case .found:
      HStack(spacing: Theme.s2) {
        Button("Skip This Version") { service.skip() }.buttonStyle(.link)
        Spacer()
        Button("Later") { service.later() }.keyboardShortcut(.cancelAction).quietButton()
        Button { service.install() } label: { Text("Update Now").padding(.horizontal, Theme.s2) }
          .buttonStyle(.borderedProminent)
          .tint(Theme.knob)
          .keyboardShortcut(.defaultAction)
      }
      .controlSize(.large)
    case .downloading(let received, let total):
      VStack(alignment: .trailing, spacing: Theme.s4) {
        progress(total > 0 ? Double(received) / Double(total) : nil)
        Button("Cancel") { service.later() }.keyboardShortcut(.cancelAction).quietButton()
      }
      .controlSize(.large)
    case .preparing(let fraction):
      progress(fraction)
    case .waiting, .installing:
      progress(nil)
    case .failed:
      HStack(spacing: Theme.s2) {
        Spacer()
        Link(destination: service.offer?.page ?? ProjectLink.releases) { Text("Download by Hand") }.quietButton()
        Button("Try Again") { service.act() }.keyboardShortcut(.defaultAction)
      }
      .controlSize(.large)
    }
  }

  @ViewBuilder
  private func progress(_ fraction: Double?) -> some View {
    if let fraction {
      ShiftProgress(fraction: fraction)
        .accessibilityElement()
        .accessibilityLabel(Text("Progress"))
        .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
    } else {
      ProgressView().progressViewStyle(.linear)
    }
  }
}

/// The Markdown our release notes use: bold lines as headings, bullets and paragraphs.
struct ReleaseNotes: View {
  enum Block: Equatable {
    case heading(String)
    case bullet(String)
    case paragraph(String)
  }

  let text: String

  static func blocks(_ text: String) -> [Block] {
    text.split(whereSeparator: \.isNewline).compactMap { line in
      let line = line.trimmingCharacters(in: .whitespaces)
      if line.isEmpty { return nil }
      if line.hasPrefix("- ") { return .bullet(String(line.dropFirst(2))) }
      if line.hasPrefix("#") { return .heading(line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)) }
      if line.hasPrefix("**"), line.hasSuffix("**"), line.count > 4 { return .heading(String(line.dropFirst(2).dropLast(2))) }
      return .paragraph(line)
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Theme.s2) {
      ForEach(Array(Self.blocks(text).enumerated()), id: \.offset) { index, block in
        switch block {
        case .heading(let text):
          Text(verbatim: text).font(.headline).padding(.top, index == 0 ? 0 : Theme.s2)
        case .bullet(let text):
          HStack(alignment: .firstTextBaseline, spacing: Theme.s2) {
            Text(verbatim: "•").foregroundStyle(.secondary).accessibilityHidden(true)
            Text(inline(text))
          }
        case .paragraph(let text):
          Text(inline(text))
        }
      }
    }
    .textSelection(.enabled)
  }

  private func inline(_ text: String) -> AttributedString {
    (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
      ?? AttributedString(text)
  }
}

struct UpdatesPage: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var service = model.updates
    Form {
      Section {
        HStack(spacing: Theme.s4) {
          AppIcon(size: 56)
          VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "BeamMac \(UpdateService.version)").font(.headline)
            Label { Text(statusText) } icon: { Image(systemName: statusSymbol) }
              .foregroundStyle(.secondary)
            if let date = service.lastCheck {
              Text("Last checked \(date.formatted(.relative(presentation: .named)))")
                .font(.caption)
                .foregroundStyle(.secondary)
            }
          }
          Spacer(minLength: 0)
          Button { isAvailable ? service.act() : service.check() } label: {
            if isAvailable {
              service.installsUpdates ? Text("Install…") : Text("Download")
            } else {
              Text("Check Now")
            }
          }
          .disabled(service.status == .checking)
        }
        .padding(.vertical, Theme.s1)
      }
      Section {
        Toggle(isOn: $service.checksAutomatically) {
          Text("Look for updates automatically")
          Text("Every time BeamMac opens and once a day. Never while you are driving.")
        }
        .toggleStyle(.switch)
        if service.installsUpdates {
          Picker(selection: $service.channel) {
            Text("Stable").tag(UpdateService.Channel.stable)
            Text(verbatim: "Beta").tag(UpdateService.Channel.beta)
          } label: {
            Text("Versions")
            switch service.channel {
            case .stable: Text("Only finished versions.")
            case .beta: Text("New features sooner, with more bugs. Back on Stable you keep this version until a newer one is out.")
            }
          }
        }
      }
      Section {
        LabeledContent {
          if model.steam.engineOutdated {
            Button("Update") { Task { await model.runSetup() } }.disabled(model.isInUse)
          }
        } label: {
          Text("Wine and DXMT")
          if model.steam.engineOutdated {
            Text("This version of BeamMac brings newer ones.")
          } else {
            Text("They come with BeamMac. BeamMP updates itself before you play online.")
          }
        }
      }
    }
    .formStyle(.grouped)
  }

  private var isAvailable: Bool {
    if case .available = model.updates.status { true } else { false }
  }

  private var statusText: LocalizedStringResource {
    switch model.updates.status {
    case .unknown: "Not checked yet."
    case .checking: "Checking…"
    case .current: "You have the newest version."
    case .available(let version, _): "Version \(version) is available."
    case .failed: "GitHub did not answer. Try again later."
    }
  }

  private var statusSymbol: String {
    switch model.updates.status {
    case .unknown: "circle.dashed"
    case .checking: "arrow.triangle.2.circlepath"
    case .current: "checkmark.circle"
    case .available: "arrow.down.circle"
    case .failed: "exclamationmark.triangle"
    }
  }
}
