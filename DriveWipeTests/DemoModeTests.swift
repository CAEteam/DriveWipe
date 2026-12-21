import Testing
@testable import DriveWipe

struct DemoModeTests {
    @Test func demoDrivesPassTheRealFilter() {
        for drive in DemoMode.drives {
            #expect(DriveFilter.isEligible(drive.disk, protectedWholeDisks: ["disk0", "disk3"]))
        }
    }

    @Test func simulatedRunnerFinishesAndReportsProgress() async throws {
        let runner = SimulatedStepRunner(stepDuration: .milliseconds(50))
        let step = try EraseOptions().steps(for: "disk4")[1]
        let result = try await runner.run(step) { _ in }
        #expect(result.status == 0)
        #expect(DiskutilOutput.latestPercent(in: result.output) == 100)
    }

    @Test func simulatedRunnerStops() async throws {
        let runner = SimulatedStepRunner(stepDuration: .seconds(5))
        let step = try EraseOptions().steps(for: "disk4")[1]
        runner.stop()
        let result = try await runner.run(step) { _ in }
        #expect(result.status != 0)
    }
}

@MainActor
struct EraseJobProgressTests {
    /// A simulated erase with a fake write counter: the job reports bytes,
    /// speed and elapsed time, and logs every step.
    @Test func jobTracksWritesAndLogs() async throws {
        let drive = DemoMode.drives[1]
        let options = EraseOptions(name: "TEST", format: .exFAT, security: .zeroPass)
        let job = EraseJob(drive: drive, options: options,
                           makeRunner: { SimulatedStepRunner(stepDuration: .seconds(5)) },
                           verify: { _ in })
        let clock = ContinuousClock.now
        job.readBytesWritten = { _ in
            // 100 MB/s from when the job starts.
            UInt64(Double((ContinuousClock.now - clock).components.seconds) * 100_000_000)
        }
        job.start()

        while job.isRunning { try await Task.sleep(for: .milliseconds(200)) }

        #expect(job.state == .succeeded)
        #expect(job.fraction == 1)
        #expect(job.bytesToWrite == UInt64(drive.disk.mediaSize))
        #expect((job.bytesWritten ?? 0) > 0)
        #expect(job.elapsed() >= 10)
        let log = job.logText
        #expect(log.contains("Options: name “TEST”, ExFAT, Zero Fill"))
        #expect(log.contains("diskutil secureErase 0 /dev/disk5"))
        #expect(log.contains("diskutil reports 50%"))
        #expect(log.contains("written"))
        #expect(log.contains("Finished in"))
    }

    @Test func cancelledJobLogsWhy() async throws {
        let job = EraseJob(drive: DemoMode.drives[1], options: EraseOptions(),
                           makeRunner: { SimulatedStepRunner(stepDuration: .seconds(30)) },
                           verify: { _ in })
        job.readBytesWritten = { _ in nil }
        job.start()
        try await Task.sleep(for: .seconds(4))
        job.cancel()
        while job.isRunning { try await Task.sleep(for: .milliseconds(200)) }

        #expect(job.state == .cancelled)
        #expect(job.logText.contains("only partly erased"))
    }
}
