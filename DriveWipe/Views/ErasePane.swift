import SwiftUI

/// Step 3: review and erase, then eject — the end of the workflow in one column.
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
                        job: job, symbol: "checkmark.circle.fill", color: .green,
                        title: "Erase Complete",
                        message: "“\(job.drive.displayName)” was erased and formatted as \(job.options.format.title) named “\(job.options.volumeName)”. Eject it below before you unplug it.",
                        isSuccess: true
                    )
                case .failed(let message):
                    ResultView(job: job, symbol: "xmark.octagon.fill", color: .red,
                               title: "Erase Failed", message: message, isSuccess: false)
                case .cancelled:
                    ResultView(
                        job: job, symbol: "exclamationmark.triangle.fill", color: .orange,
                        title: "Erase Stopped",
                        message: "The drive is only partly erased and may not be usable. Erase it again before you use it.",
                        isSuccess: false
                    )
                }
            } else {
                ReviewView()
            }

            Spacer(minLength: 0)
            Divider()
            EjectSection()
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
                if let drive {
                    row("Time", EraseEstimate.label(model.options.security, size: drive.disk.mediaSize,
                                                    speed: drive.speedEstimate))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }

        Label("Erasing permanently removes everything on the drive. This can't be undone.",
              systemImage: "exclamationmark.triangle.fill")
            .symbolRenderingMode(.multicolor)
            .font(.callout)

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
    @State private var showingLog = false

    var body: some View {
        Text("Erasing “\(job.drive.displayName)”")
            .font(.headline)

        ProgressView(value: job.fraction)
            .accessibilityValue(percentText)

        HStack(alignment: .firstTextBaseline) {
            Text(job.phaseTitle)
            Spacer()
            Text(percentText)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }

        if let written = job.bytesWritten, let total = job.bytesToWrite {
            Text(writtenText(written: written, total: total))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }

        // Ticks every second without the job publishing anything.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 4) {
                GridRow {
                    Text("Elapsed").foregroundStyle(.secondary)
                    Text(EraseEstimate.clock(job.elapsed(at: context.date))).monospacedDigit()
                }
                GridRow {
                    Text("Time left").foregroundStyle(.secondary)
                    Text(job.timeRemaining.map { EraseEstimate.roughly($0) } ?? "Working it out…")
                }
            }
        }

        if job.isStalled {
            Label("Nothing has been written to the drive for \(Int(job.stalledSeconds / 60)) minutes. Check the cable and the drive's power, or open the log.",
                  systemImage: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text("Keep the drive connected. Your Mac won't go to sleep until this is done.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }

        HStack {
            Button("Show Log") { showingLog = true }
            Button {
                confirmingStop = true
            } label: {
                Text("Stop…").frame(maxWidth: .infinity)
            }
        }
        .controlSize(.large)
        .confirmationDialog("Stop erasing?", isPresented: $confirmingStop) {
            Button("Stop Erasing", role: .destructive) { job.cancel() }
            Button("Keep Erasing", role: .cancel) {}
        } message: {
            Text("The drive will be left partly erased and won't be usable until you erase it again.")
        }
        .sheet(isPresented: $showingLog) { EraseLogView(job: job) }
    }

    private var percentText: String {
        // One decimal place, so very large drives still show movement.
        job.fraction.formatted(.percent.precision(.fractionLength(job.fraction < 0.995 ? 1 : 0)))
    }

    private func writtenText(written: UInt64, total: UInt64) -> String {
        var text = "\(EraseEstimate.bytes(written)) of \(EraseEstimate.bytes(total)) written"
        if let speed = job.bytesPerSecond { text += " · \(EraseEstimate.speed(speed))" }
        return text
    }
}

private struct ResultView: View {
    @Environment(AppModel.self) private var model
    let job: EraseJob
    let symbol: String
    let color: Color
    let title: String
    let message: String
    let isSuccess: Bool

    @State private var showingLog = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 30))
                .foregroundStyle(color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(message).fixedSize(horizontal: false, vertical: true)
                Text("Took \(EraseEstimate.clock(job.elapsed())).")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }

        HStack {
            // After success the next step is Eject (below); this just starts over.
            Button(isSuccess ? "Erase Another Drive" : "Start Over") {
                model.finishJob()
            }
            .help("Go back to step 1 without ejecting")
            Button("Show Log") { showingLog = true }
        }
        .controlSize(.large)
        .sheet(isPresented: $showingLog) { EraseLogView(job: job) }
    }
}

/// Always at the bottom of step 3, so the last step is in view from the start.
private struct EjectSection: View {
    @Environment(AppModel.self) private var model

    private var erased: Bool { model.job?.state == .succeeded }

    private var hint: String {
        if model.isErasing { return "Available when erasing finishes." }
        if erased { return "Eject the drive before you unplug it." }
        return "Eject now if this isn't the drive you want, or after erasing."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Eject")
                .font(.headline)
            Text(hint)
                .font(.callout)
                .foregroundStyle(.secondary)

            if erased {
                ejectButton
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            } else {
                ejectButton
            }
        }
    }

    private var ejectButton: some View {
        Button {
            model.ejectDrive()
        } label: {
            HStack {
                if model.isEjecting {
                    ProgressView().controlSize(.small)
                    Text("Ejecting…")
                } else {
                    Label(model.ejectTarget.map { "Eject “\($0.displayName)”" } ?? "Eject", systemImage: "eject")
                }
            }
            .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        .help("Eject the drive (⌘E)")
        .disabled(!model.canEject)
    }
}
