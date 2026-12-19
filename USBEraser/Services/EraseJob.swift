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

/// One erase of one drive: runs each diskutil step and reports progress.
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

    let id = UUID()
    let drive: Drive
    let options: EraseOptions

    private(set) var state: State = .running
    private(set) var fraction: Double = 0
    private(set) var phaseTitle = "Preparing…"
    private(set) var statusLine = ""
    private(set) var timeRemaining: TimeInterval?

    @ObservationIgnored private let verify: Verifier
    @ObservationIgnored private var current: StreamingProcess?
    @ObservationIgnored private var cancelRequested = false

    init(drive: Drive, options: EraseOptions, verify: @escaping Verifier) {
        self.drive = drive
        self.options = options
        self.verify = verify
    }

    var isRunning: Bool { state == .running }

    func start() {
        Task { await run() }
    }

    func cancel() {
        guard isRunning else { return }
        cancelRequested = true
        phaseTitle = "Stopping…"
        current?.stop()
    }

    private func run() async {
        let sleepAssertion = SleepAssertion(reason: "Erasing \(drive.displayName)")
        defer { sleepAssertion.release() }

        do {
            let steps = try options.steps(for: drive.id)
            var completed = 0.0
            for (index, step) in steps.enumerated() {
                if cancelRequested { state = .cancelled; return }
                try verify(index == 0)

                phaseTitle = step.title
                statusLine = ""
                timeRemaining = nil
                let started = Date()
                let base = completed
                let process = StreamingProcess()
                current = process
                let result = try await process.run(arguments: step.arguments) { [weak self] text in
                    Task { @MainActor in
                        self?.handleOutput(text, step: step, base: base, started: started)
                    }
                }
                current = nil

                if cancelRequested { state = .cancelled; return }
                guard result.status == 0 else {
                    throw EraseError.diskutil(DiskutilOutput.errorSummary(output: result.output, status: result.status))
                }
                completed += step.weight
                fraction = completed
            }
            fraction = 1
            timeRemaining = nil
            state = .succeeded
        } catch {
            state = cancelRequested ? .cancelled : .failed(error.localizedDescription)
        }
    }

    private func handleOutput(_ text: String, step: EraseStep, base: Double, started: Date) {
        guard isRunning, !cancelRequested else { return }
        if let line = DiskutilOutput.latestStatusLine(in: text) { statusLine = line }
        guard let percent = DiskutilOutput.latestPercent(in: text) else { return }

        let stepFraction = percent / 100
        fraction = max(fraction, min(base + stepFraction * step.weight, 1))
        if step.kind == .overwrite, stepFraction > 0.01 {
            let elapsed = Date().timeIntervalSince(started)
            timeRemaining = elapsed * (1 - stepFraction) / stepFraction
        }
    }
}
