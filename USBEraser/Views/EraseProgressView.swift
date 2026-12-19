import SwiftUI

struct EraseProgressView: View {
    @Environment(AppModel.self) private var model
    let job: EraseJob

    @State private var confirmingStop = false

    var body: some View {
        Group {
            switch job.state {
            case .running:
                running
            case .succeeded:
                ResultView(
                    symbol: "checkmark.circle.fill", color: .green,
                    title: "Erase Complete",
                    message: "“\(job.drive.displayName)” was erased and formatted as \(job.options.format.title) named “\(job.options.volumeName)”.",
                    showEject: true
                )
            case .failed(let message):
                ResultView(
                    symbol: "xmark.octagon.fill", color: .red,
                    title: "Erase Failed", message: message, showEject: false
                )
            case .cancelled:
                ResultView(
                    symbol: "exclamationmark.triangle.fill", color: .orange,
                    title: "Erase Stopped",
                    message: "The drive is only partly erased and may not be usable. Erase it again before you use it.",
                    showEject: false
                )
            }
        }
        .padding(24)
        .frame(width: 440)
    }

    private var running: some View {
        VStack(alignment: .leading, spacing: 14) {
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

            HStack {
                Spacer()
                Button("Stop…") { confirmingStop = true }
                    .keyboardShortcut(.cancelAction)
            }
            .controlSize(.large)
        }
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
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 34))
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.headline)
                    Text(message).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Spacer()
                if showEject, let job = model.job {
                    Button {
                        let drive = job.drive
                        model.finishJob()
                        Task { await model.eject(drive) }
                    } label: {
                        Label("Eject", systemImage: "eject")
                    }
                }
                Button("Done") { model.finishJob() }
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
    }
}
