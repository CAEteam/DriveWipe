import Foundation
import Observation

enum EraseError: LocalizedError {
    case driveChanged
    case diskutil(String)

    var errorDescription: String? {
        switch self {
        case .driveChanged:
            "The drive was disconnected or changed, so nothing more was erased. Reconnect it and try again."
        case .diskutil(let message):
            message
        }
    }
}

/// Runs one erase step. The real one calls diskutil; demo mode uses a simulation.
protocol EraseStepRunner: AnyObject {
    func run(_ step: EraseStep, onOutput: @escaping @Sendable (String) -> Void) async throws -> (status: Int32, output: String)
    func stop()
}

/// Runs a step's diskutil command in a pseudo-terminal.
final class DiskutilStepRunner: EraseStepRunner {
    private let process = StreamingProcess()

    func run(_ step: EraseStep, onOutput: @escaping @Sendable (String) -> Void) async throws -> (status: Int32, output: String) {
        try await process.run(arguments: step.arguments, onOutput: onOutput)
    }

    func stop() { process.stop() }
}

/// One erase of one drive: runs each diskutil step and reports progress.
///
/// diskutil only prints progress in 10% steps, which can be hours apart on a
/// large drive. During the overwrite, progress and speed come from the disk's
/// own write counter instead, read every 2 seconds.
@Observable
@MainActor
final class EraseJob: Identifiable {
    enum State: Equatable {
        case running
        case succeeded
        case failed(String)
        case cancelled
    }

    /// Called before each step. `isFirstStep` asks for the strict check.
    typealias Verifier = @MainActor (_ isFirstStep: Bool) throws -> Void

    /// Show a warning once nothing has been written for this long.
    static let stallWarningAfter: TimeInterval = 120

    let id = UUID()
    let drive: Drive
    let options: EraseOptions

    private(set) var state: State = .running
    private(set) var fraction: Double = 0
    private(set) var phaseTitle = "Preparing…"
    private(set) var statusLine = ""
    private(set) var timeRemaining: TimeInterval?
    private(set) var startedAt = Date()
    private(set) var finishedAt: Date?

    /// Overwrite progress from the disk's write counter (nil if unavailable).
    private(set) var bytesWritten: UInt64?
    private(set) var bytesToWrite: UInt64?
    private(set) var bytesPerSecond: Double?
    private(set) var stalledSeconds: TimeInterval = 0

    private(set) var log: [EraseLogEntry] = []
    private(set) var logFileURL: URL?

    @ObservationIgnored private let verify: Verifier
    @ObservationIgnored private let makeRunner: () -> EraseStepRunner
    @ObservationIgnored private var current: EraseStepRunner?
    @ObservationIgnored private var cancelRequested = false
    @ObservationIgnored private var logFile: EraseLogFile?
    @ObservationIgnored private var loggedOutputLines = 0
    @ObservationIgnored private var lastLoggedPercent: Double?
    @ObservationIgnored private var lastProgressLog: Date?
    @ObservationIgnored private var stallLogged = false
    /// Reads a disk's write counter. Replaced in demo mode and tests.
    @ObservationIgnored var readBytesWritten: (String) -> UInt64? = DiskActivity.bytesWritten(bsdName:)

    init(drive: Drive, options: EraseOptions,
         makeRunner: @escaping () -> EraseStepRunner = { DiskutilStepRunner() },
         verify: @escaping Verifier) {
        self.drive = drive
        self.options = options
        self.makeRunner = makeRunner
        self.verify = verify
    }

    var isRunning: Bool { state == .running }

    /// Time since the erase started, or how long it took once finished.
    func elapsed(at now: Date = Date()) -> TimeInterval {
        (finishedAt ?? now).timeIntervalSince(startedAt)
    }

    var isStalled: Bool { isRunning && stalledSeconds >= Self.stallWarningAfter }

    func start() {
        Task { await run() }
    }

    func cancel() {
        guard isRunning else { return }
        cancelRequested = true
        phaseTitle = "Stopping…"
        addLog("Stop requested.")
        current?.stop()
    }

    // MARK: - Running

    private func run() async {
        let sleepAssertion = SleepAssertion(reason: "Erasing \(drive.displayName)")
        startedAt = Date()
        logFile = EraseLogFile(driveID: drive.id, date: startedAt)
        logFileURL = logFile?.url
        addLog("Erasing “\(drive.displayName)”: \(drive.id), \(drive.capacityText), \(drive.modelText)")
        addLog("Options: name “\(options.volumeName)”, \(options.format.title), \(options.security.title)")

        await perform()

        finishedAt = Date()
        timeRemaining = nil
        let took = EraseEstimate.clock(elapsed())
        switch state {
        case .succeeded: addLog("Finished in \(took).")
        case .cancelled: addLog("Stopped after \(took). The drive is only partly erased.", problem: true)
        case .failed(let message): addLog("Failed after \(took): \(message)", problem: true)
        case .running: break
        }
        sleepAssertion.release()
        logFile = nil
    }

    private func perform() async {
        do {
            let steps = try options.steps(for: drive.id)
            var completed = 0.0
            for (index, step) in steps.enumerated() {
                if cancelRequested { state = .cancelled; return }
                try verify(index == 0)

                phaseTitle = step.title
                statusLine = ""
                timeRemaining = nil
                loggedOutputLines = 0
                lastLoggedPercent = nil
                addLog("Step \(index + 1) of \(steps.count): diskutil \(step.arguments.joined(separator: " "))")

                let started = Date()
                let base = completed
                let writeMonitor = step.kind == .overwrite ? startWriteMonitor(step: step, base: base) : nil
                let runner = makeRunner()
                current = runner
                let result: (status: Int32, output: String)
                do {
                    result = try await runner.run(step) { [weak self] text in
                        Task { @MainActor in
                            self?.handleOutput(text, step: step, base: base, started: started)
                        }
                    }
                } catch {
                    writeMonitor?.cancel()
                    throw error
                }
                writeMonitor?.cancel()
                current = nil
                stalledSeconds = 0

                if cancelRequested { state = .cancelled; return }
                guard result.status == 0 else {
                    throw EraseError.diskutil(DiskutilOutput.errorSummary(output: result.output, status: result.status))
                }
                addLog("Step \(index + 1) finished in \(EraseEstimate.clock(Date().timeIntervalSince(started))).")
                completed += step.weight
                fraction = completed
            }
            fraction = 1
            state = .succeeded
        } catch {
            state = cancelRequested ? .cancelled : .failed(error.localizedDescription)
        }
    }

    /// Polls the disk's write counter during an overwrite step.
    private func startWriteMonitor(step: EraseStep, base: Double) -> Task<Void, Never>? {
        let bsdName = drive.id
        let total = UInt64(max(drive.disk.mediaSize, 0)) * UInt64(max(options.security.passCount, 1))
        guard let baseline = readBytesWritten(bsdName) else {
            addLog("This drive doesn't report bytes written, so progress comes from diskutil only (in 10% steps).")
            return nil
        }
        bytesToWrite = total
        bytesWritten = 0
        let read = readBytesWritten
        let monitorStart = Date()
        return Task { [weak self] in
            var tracker = ThroughputTracker()
            while !Task.isCancelled {
                if let now = read(bsdName) {
                    let written = now >= baseline ? now - baseline : 0
                    let time = Date().timeIntervalSince(monitorStart)
                    tracker.add(time: time, bytes: written)
                    self?.updateWriteProgress(written: written, total: total, speed: tracker.bytesPerSecond,
                                              stalled: tracker.stalledFor(now: time), step: step, base: base)
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func updateWriteProgress(written: UInt64, total: UInt64, speed: Double?, stalled: TimeInterval,
                                     step: EraseStep, base: Double) {
        guard isRunning, !cancelRequested else { return }
        bytesWritten = written
        if let speed { bytesPerSecond = speed }
        stalledSeconds = stalled

        if total > 0 {
            let stepFraction = min(Double(written) / Double(total), 0.999)
            fraction = max(fraction, base + stepFraction * step.weight)
            if let speed, speed > 0 {
                timeRemaining = Double(total - min(written, total)) / speed
            }
        }

        if stalled >= Self.stallWarningAfter {
            if !stallLogged {
                addLog("Nothing has been written to the drive for \(Int(stalled / 60)) minutes.", problem: true)
                stallLogged = true
            }
        } else if stallLogged {
            addLog("Writing resumed.")
            stallLogged = false
        }

        if lastProgressLog.map({ Date().timeIntervalSince($0) >= 60 }) ?? true {
            lastProgressLog = Date()
            addLog(progressSummary(written: written, total: total))
        }
    }

    /// "12.1% · 2.18 TB of 18 TB written · 205 MB/s"
    func progressSummary(written: UInt64, total: UInt64) -> String {
        var parts: [String] = []
        if total > 0 {
            parts.append((Double(written) / Double(total)).formatted(.percent.precision(.fractionLength(1))))
        }
        parts.append("\(EraseEstimate.bytes(written)) of \(EraseEstimate.bytes(total)) written")
        if let bytesPerSecond { parts.append(EraseEstimate.speed(bytesPerSecond)) }
        return parts.joined(separator: " · ")
    }

    private func handleOutput(_ text: String, step: EraseStep, base: Double, started: Date) {
        guard isRunning, !cancelRequested else { return }

        let lines = DiskutilOutput.lines(in: text)
        if lines.count > loggedOutputLines {
            for line in lines[loggedOutputLines...] { addLog("diskutil: \(line)") }
            loggedOutputLines = lines.count
        }
        if let line = lines.last { statusLine = line }

        guard let percent = DiskutilOutput.latestPercent(in: text) else { return }
        if percent != lastLoggedPercent {
            lastLoggedPercent = percent
            addLog("diskutil reports \(Int(percent))%")
        }
        let stepFraction = percent / 100
        fraction = max(fraction, min(base + stepFraction * step.weight, 1))
        // Only fall back to diskutil's coarse numbers when there's no live speed.
        if step.kind == .overwrite, bytesPerSecond == nil, stepFraction > 0.01 {
            let elapsed = Date().timeIntervalSince(started)
            timeRemaining = elapsed * (1 - stepFraction) / stepFraction
        }
    }

    // MARK: - Log

    private func addLog(_ text: String, problem: Bool = false) {
        let entry = EraseLogEntry(date: Date(), text: text, isProblem: problem)
        log.append(entry)
        if log.count > 2_000 { log.removeFirst(log.count - 2_000) }
        logFile?.write(entry)
    }

    /// The whole log as plain text, for copying.
    var logText: String {
        log.map { entry in
            let time = entry.date.formatted(date: .omitted, time: .standard)
            return "\(time)\(entry.isProblem ? " !" : "")  \(entry.text)"
        }
        .joined(separator: "\n")
    }
}

#if DEBUG
extension EraseJob {
    /// Demo mode: a job frozen in one state, for repeatable screenshots.
    /// It is never started, so it runs no steps.
    static func frozen(drive: Drive, options: EraseOptions, state: State,
                       fraction: Double, phaseTitle: String, statusLine: String = "",
                       timeRemaining: TimeInterval? = nil, elapsed: TimeInterval,
                       bytesWritten: UInt64? = nil, bytesPerSecond: Double? = nil) -> EraseJob {
        let job = EraseJob(drive: drive, options: options,
                           makeRunner: { SimulatedStepRunner() }, verify: { _ in })
        let now = Date()
        job.state = state
        job.fraction = fraction
        job.phaseTitle = phaseTitle
        job.statusLine = statusLine
        job.timeRemaining = timeRemaining
        job.startedAt = now.addingTimeInterval(-elapsed)
        if state != .running { job.finishedAt = now }
        job.bytesWritten = bytesWritten
        job.bytesToWrite = bytesWritten == nil ? nil : UInt64(drive.disk.mediaSize) * UInt64(max(options.security.passCount, 1))
        job.bytesPerSecond = bytesPerSecond
        let sample: [(TimeInterval, String)] = [
            (0, "Erasing “\(drive.displayName)”: \(drive.id), \(drive.capacityText), \(drive.modelText)"),
            (0, "Options: name “\(options.volumeName)”, \(options.format.title), \(options.security.title)"),
            (0, "Step 1 of 3: diskutil unmountDisk /dev/\(drive.id)"),
            (1, "diskutil: Unmount of all volumes on \(drive.id) was successful"),
            (1, "Step 2 of 3: diskutil secureErase 0 /dev/\(drive.id)"),
            (2, "diskutil: Started erase on \(drive.id)"),
        ]
        for (offset, text) in sample {
            job.log.append(EraseLogEntry(date: job.startedAt.addingTimeInterval(offset), text: text, isProblem: false))
        }
        if let bytesWritten, let total = job.bytesToWrite {
            job.log.append(EraseLogEntry(date: now, text: job.progressSummary(written: bytesWritten, total: total), isProblem: false))
        }
        return job
    }
}
#endif
