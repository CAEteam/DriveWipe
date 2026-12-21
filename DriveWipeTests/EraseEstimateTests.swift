import Foundation
import Testing
@testable import DriveWipe

struct EraseEstimateTests {
    private let eighteenTB: Int64 = 18_000_207_937_536

    @Test func hardDriveOnUSB3IsLimitedByTheDisk() {
        let speed = WriteSpeedEstimate.assumed(mediumType: "Rotational", usbLinkMbps: 5_000)
        #expect(speed.bytesPerSecond == 180_000_000)
        #expect(speed.basis == "a hard drive on USB 3")
        #expect(speed.isInformed)
    }

    @Test func ssdOnUSB2IsLimitedByTheLink() {
        let speed = WriteSpeedEstimate.assumed(mediumType: "Solid State", usbLinkMbps: 480)
        #expect(speed.bytesPerSecond == 48_000_000)
        #expect(speed.basis == "an SSD on USB 2")
    }

    @Test func unknownDriveUsesTheDefault() {
        let speed = WriteSpeedEstimate.assumed(mediumType: nil, usbLinkMbps: nil)
        #expect(speed == .unknown)
        #expect(!speed.isInformed)
    }

    @Test func eighteenTerabyteZeroFillTakesAboutADay() {
        let speed = WriteSpeedEstimate.assumed(mediumType: "Rotational", usbLinkMbps: 5_000)
        let seconds = EraseEstimate.overwriteSeconds(.zeroPass, size: eighteenTB, speed: speed)
        #expect(seconds.map { Int($0 / 3_600) } == 27)
        #expect(EraseEstimate.label(.zeroPass, size: eighteenTB, speed: speed) == "About 28 hours")
        #expect(EraseEstimate.label(.threePass, size: eighteenTB, speed: speed) == "About 3.5 days")
    }

    @Test func quickHasNoOverwrite() {
        #expect(EraseEstimate.overwriteSeconds(.quick, size: eighteenTB, speed: .unknown) == nil)
        #expect(EraseEstimate.label(.quick, size: eighteenTB, speed: .unknown) == "Under a minute")
    }

    static let wording: [(seconds: TimeInterval, text: String)] = [
        (30, "under a minute"),
        (60, "about 1 minute"),
        (720, "about 12 minutes"),
        (3_600, "about 1 hour"),
        (12_000, "about 3 hours 20 minutes"),
        (100_800, "about 28 hours"),
        (216_000, "about 2.5 days"),
        (259_200, "about 3 days"),
    ]

    @Test(arguments: wording)
    func roughWording(_ example: (seconds: TimeInterval, text: String)) {
        #expect(EraseEstimate.roughly(example.seconds) == example.text)
    }

    @Test func clockFormat() {
        #expect(EraseEstimate.clock(0) == "0:00")
        #expect(EraseEstimate.clock(247) == "4:07")
        #expect(EraseEstimate.clock(3_729) == "1:02:09")
        #expect(EraseEstimate.clock(26 * 3_600 + 14 * 60 + 3) == "26:14:03")
    }

    @Test func trackerMeasuresSpeedOverTheWindow() {
        var tracker = ThroughputTracker(window: 30)
        #expect(tracker.bytesPerSecond == nil)
        for second in stride(from: 0, through: 60, by: 2) {
            tracker.add(time: TimeInterval(second), bytes: UInt64(second) * 200_000_000)
        }
        #expect(tracker.bytesPerSecond == 200_000_000)
        #expect(tracker.stalledFor(now: 60) == 0)
    }

    @Test func trackerNoticesWhenWritingStops() {
        var tracker = ThroughputTracker(window: 30)
        tracker.add(time: 0, bytes: 0)
        tracker.add(time: 2, bytes: 1_000)
        for second in stride(from: 4, through: 200, by: 2) {
            tracker.add(time: TimeInterval(second), bytes: 1_000)
        }
        #expect(tracker.stalledFor(now: 200) == 198)
        #expect(tracker.bytesPerSecond == 0)
    }

    /// The counter progress relies on can be read without admin rights.
    @Test func startupDiskReportsBytesWritten() throws {
        let boot = try #require(StartupDisk.load().sorted().first)
        #expect(DiskActivity.bytesWritten(bsdName: boot) != nil)
    }

    @Test func badNamesAreRejected() {
        #expect(DiskActivity.bytesWritten(bsdName: "../disk0") == nil)
        #expect(DiskActivity.bytesWritten(bsdName: "disk999") == nil)
    }
}
