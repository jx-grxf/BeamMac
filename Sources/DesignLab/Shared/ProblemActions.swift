import SwiftUI

/// What went wrong and why, or what the reader needs to know before clicking.
struct NoticeView: View {
  let notice: Notice
  var titleFont: Font = .title3.weight(.semibold)

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Theme.s2) {
      if notice.isProblem {
        Image(systemName: "exclamationmark.triangle.fill")
          .foregroundStyle(.orange)
          .font(titleFont)
      }
      VStack(alignment: .leading, spacing: Theme.s1) {
        Text(notice.title).font(titleFont)
        Text(notice.text)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

/// Where everything goes and how much room is there, before anything is loaded.
struct LocationRow: View {
  @Environment(LabModel.self) private var model

  var body: some View {
    HStack(spacing: Theme.s3) {
      Image(systemName: "internaldrive")
        .font(.title3)
        .foregroundStyle(.secondary)
        .frame(width: 20)
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: model.diskName).font(.body.weight(.medium))
        Text("\(LabModel.bytes(model.freeSpace)) free, about 70 GB needed")
          .font(.callout)
          .monospacedDigit()
          .foregroundStyle(model.stage == .lowSpace ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
      }
      Spacer(minLength: Theme.s3)
      if model.stage == .welcome { Button("Change…") {} }
    }
    .padding(Theme.s3)
  }
}

/// Quitting throws away the current drive, so it always asks first.
struct QuitGameButton: View {
  @Environment(LabModel.self) private var model
  @State private var asks = false

  var body: some View {
    Button("Quit Game…") { asks = true }
      .confirmationDialog("Quit BeamNG.drive?", isPresented: $asks) {
        Button("Quit Game", role: .destructive) { model.pressMainButton() }
      } message: {
        Text("Your current drive ends. Anything you have not saved in the game is lost.")
      }
  }
}

struct CopyReportButton: View {
  @State private var copied = false

  var body: some View {
    Button {
      copied = true
      Task {
        try? await Task.sleep(for: .seconds(2))
        copied = false
      }
    } label: {
      // Both labels keep the button's width while the text changes.
      ZStack {
        Label("Copy Report", systemImage: "doc.on.doc").opacity(copied ? 0 : 1)
        Label("Copied", systemImage: "checkmark").opacity(copied ? 1 : 0)
      }
    }
    .help(Text("Versions, settings and the last messages. Nothing from your Steam account."))
  }
}
