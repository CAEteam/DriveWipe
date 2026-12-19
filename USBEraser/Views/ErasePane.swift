import SwiftUI

/// Step 3: review, erase, and follow progress in place.
struct ErasePane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let job = model.job {
                switch job.state {
                case .running:
                    RunningView(job: job)
                case .succeeded:
                    ResultView(
                        symbol: "checkmark.circle.fill", color: .green,
                        title: "Erase Complete",
                        message: "“\(job.drive.displayName)” was erased and formatted as \(job.options.format.title) named “\(job.options.volumeName)”.",
                        showEject: true
                    )
                case .failed(let message):
                    ResultView(symbol: "xmark.octagon.fill", color: .red,
                               title: "Erase Failed", message: message, showEject: false)
                case .cancelled:
                    ResultView(
                        symbol: "exclamationmark.triangle.fill", color: .orange,
                        title: "Erase Stopped",
                        message: "The drive is only partly erased and may not be usable. Erase it again before you use it.",
                        showEject: false
                    )
                }
            } else {
                ReviewView()
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct ReviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let drive = model.confirmedDrive

        GroupBox {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 8) {
                row("Drive", drive.map { "\($0.displayName) (\($0.capacityText))" } ?? "—")
                row("New name", model.options.volumeName)
                row("Format", model.options.format.title)
                row("Security", model.options.security.title)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }

        Label("Erasing permanently removes everything on the drive. This can't be undone.",
              systemImage: "exclamationmark.triangle.fill")
            .symbolRenderingMode(.multicolor)
            .font(.callout)

        Spacer(minLength: 0)

        Button(role: .destructive) {
            model.requestErase()
        } label: {
            Text("Erase…").frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(.red)
        .controlSize(.large)
        .help("Erase the drive (⇧⌘E)")
        .disabled(!model.canErase)
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            Text(value).lineLimit(2)
        }
    }
}

private struct RunningView: View {
    let job: EraseJob
    @State private var confirmingStop = false

    var body: some View {
        Text("Erasing “\(job.drive.displayName)”")
            .font(.headline)

        ProgressView(value: job.fraction)
            .accessibilityValue(job.fraction.formatted(.percent.precision(.fractionLength(0))))

        HStack(alignment: .firstTextBaseline) {
            Text(job.phaseTitle)
            Spacer()
            Text(job.fraction.formatted(.percent.precision(.fractionLength(0))))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }

        if let remaining = job.timeRemaining {
            Text("About \(Duration.seconds(remaining).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide, maximumUnitCount: 2))) left")
                .foregroundStyle(.secondary)
        }

        if !job.statusLine.isEmpty {
            Text(job.statusLine)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }

        Text("Keep the drive connected. Your Mac won't go to sleep until this is done.")
            .font(.callout)
            .foregroundStyle(.secondary)

        Spacer(minLength: 0)

        Button {
            confirmingStop = true
        } label: {
            Text("Stop…").frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        .confirmationDialog("Stop erasing?", isPresented: $confirmingStop) {
            Button("Stop Erasing", role: .destructive) { job.cancel() }
            Button("Keep Erasing", role: .cancel) {}
        } message: {
            Text("The drive will be left partly erased and won't be usable until you erase it again.")
        }
    }
}

private struct ResultView: View {
    @Environment(AppModel.self) private var model
    let symbol: String
    let color: Color
    let title: String
    let message: String
    let showEject: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 30))
                .foregroundStyle(color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(message).fixedSize(horizontal: false, vertical: true)
            }
        }

        Spacer(minLength: 0)

        HStack {
            if showEject, let job = model.job {
                Button {
                    let drive = job.drive
                    model.finishJob()
                    Task { await model.eject(drive) }
                } label: {
                    Label("Eject", systemImage: "eject").frame(maxWidth: .infinity)
                }
            }
            Button {
                model.finishJob()
            } label: {
                Text("Done").frame(maxWidth: .infinity)
            }
            .keyboardShortcut(.defaultAction)
        }
        .controlSize(.large)
    }
}
