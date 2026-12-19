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
