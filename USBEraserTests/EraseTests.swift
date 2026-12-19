import Testing
@testable import USBEraser

struct DiskutilOutputTests {
    @Test func readsLatestPercent() {
        let text = "Started erase on disk4\r\n[ / 0%..10%..20%..30%"
        #expect(DiskutilOutput.latestPercent(in: text) == 30)
    }

    @Test func ignoresSpinnerBackspaces() {
        let text = "[ \u{8}/\u{8}-\u{8}\\ 0%..10%..20%..30%..40%..50%..60%..70%..80%..90%..100% ]"
        #expect(DiskutilOutput.latestPercent(in: text) == 100)
    }

    @Test func noPercentYet() {
        #expect(DiskutilOutput.latestPercent(in: "Started erase on disk4") == nil)
    }

    @Test func statusLineSkipsProgressBar() {
        let text = "Started erase on disk4\r\nUnmounting disk\r\n[ | 0%..10%.. ]"
        #expect(DiskutilOutput.latestStatusLine(in: text) == "Unmounting disk")
    }

    @Test func errorSummaryPrefersErrorLines() {
        let text = "Started erase on disk4\nError: -69877: Couldn't open device\n"
        #expect(DiskutilOutput.errorSummary(output: text, status: 1) == "Error: -69877: Couldn't open device")
    }

    @Test func errorSummaryWithNoOutput() {
        #expect(DiskutilOutput.errorSummary(output: "", status: 3) == "diskutil stopped with code 3.")
    }
}

struct EraseOptionsTests {
    @Test func quickEraseCommands() throws {
        let options = EraseOptions(name: "Stick", format: .exFAT, security: .quick)
        let steps = try options.steps(for: "disk4")
        #expect(steps.map(\.arguments) == [
            ["unmountDisk", "/dev/disk4"],
            ["eraseDisk", "ExFAT", "Stick", "GPT", "/dev/disk4"],
        ])
        #expect(abs(steps.map(\.weight).reduce(0, +) - 1) < 0.0001)
    }

    @Test(arguments: [(EraseSecurity.zeroPass, "0"), (.randomPass, "1"), (.threePass, "4")])
    func secureEraseLevels(security: EraseSecurity, level: String) throws {
        let options = EraseOptions(name: "Stick", format: .apfs, security: security)
        let steps = try options.steps(for: "disk7")
        #expect(steps.map(\.kind) == [.unmount, .overwrite, .format])
        #expect(steps[1].arguments == ["secureErase", level, "/dev/disk7"])
        #expect(steps[2].arguments == ["eraseDisk", "APFS", "Stick", "GPT", "/dev/disk7"])
        #expect(abs(steps.map(\.weight).reduce(0, +) - 1) < 0.0001)
    }

    @Test(arguments: ["disk4s1", "disk", "/dev/disk4", "disk4 ", ""])
    func refusesNonWholeDisks(name: String) {
        #expect(throws: EraseOptions.StepError.self) {
            try EraseOptions().steps(for: name)
        }
    }

    @Test func fat32NamesAreUppercased() {
        #expect(EraseOptions(name: " backup ", format: .fat32).volumeName == "BACKUP")
    }

    @Test func emptyNameBecomesUntitled() {
        #expect(EraseOptions(name: "   ", format: .apfs).volumeName == "Untitled")
    }

    @Test func nameRules() {
        #expect(EraseOptions(name: "Twelve chars", format: .exFAT).nameProblem != nil)
        #expect(EraseOptions(name: "Eleven char", format: .exFAT).nameProblem == nil)
        #expect(EraseOptions(name: "A.B", format: .fat32).nameProblem != nil)
        #expect(EraseOptions(name: "Café", format: .fat32).nameProblem != nil)
        #expect(EraseOptions(name: "Photos: 2026", format: .apfs).nameProblem != nil)
        #expect(EraseOptions(name: "Photos 2026 Backup Drive", format: .apfs).nameProblem == nil)
    }

    @Test func badNameBlocksCommands() {
        #expect(throws: EraseOptions.StepError.self) {
            try EraseOptions(name: "A/B", format: .exFAT).steps(for: "disk4")
        }
    }
}
