#if DEBUG
import AppKit
import Foundation

/// Debug-only demo mode with fake USB drives, for screenshots and UI tests.
///
/// Turn it on with launch arguments:
///   -DemoScene choose|options|erasing|done
///   -DemoAppearance light|dark        (optional)
///
/// Nothing here can reach a real disk: the drive list is fixed, erase steps
/// use `SimulatedStepRunner` instead of diskutil, and Eject is simulated.
/// Release builds don't contain any of this code.
enum DemoScene: String, CaseIterable {
    case choose, options, erasing, done
}

enum DemoMode {
    static var scene: DemoScene? {
        UserDefaults.standard.string(forKey: "DemoScene").flatMap(DemoScene.init(rawValue:))
    }

    static var appearance: NSAppearance? {
        switch UserDefaults.standard.string(forKey: "DemoAppearance") {
        case "dark": NSAppearance(named: .darkAqua)
        case "light": NSAppearance(named: .aqua)
        default: nil
        }
    }

    static let drives: [Drive] = [
        Drive(
            disk: DiskDescription(
                bsdName: "disk4", isWhole: true, isInternal: false, deviceProtocol: "USB",
                deviceVendor: "WD", deviceModel: "Elements 25A3",
                devicePath: "IOService:/demo/usb@1/WD Elements 25A3",
                mediaPath: "IODeviceTree:/demo/usb@1/@0:0",
                mediaName: "WD Elements 25A3 Media", mediaContent: "GUID_partition_scheme",
                mediaSize: 18_000_207_937_536, mediaUUID: "D3A0D3A0-0000-4000-8000-000000000004"
            ),
            volumes: [Drive.Volume(name: "BACKUP", url: nil)],
            speedEstimate: .assumed(mediumType: "Rotational", usbLinkMbps: 5_000)
        ),
        Drive(
            disk: DiskDescription(
                bsdName: "disk5", isWhole: true, isInternal: false, deviceProtocol: "USB",
                deviceVendor: "SanDisk", deviceModel: "Ultra Fit",
                devicePath: "IOService:/demo/usb@2/SanDisk Ultra Fit",
                mediaPath: "IODeviceTree:/demo/usb@2/@0:0",
                mediaName: "SanDisk Ultra Fit Media", mediaContent: "FDisk_partition_scheme",
                mediaSize: 64_023_257_088, mediaUUID: "D3A0D3A0-0000-4000-8000-000000000005"
            ),
            volumes: [Drive.Volume(name: "PHOTOS", url: nil)],
            speedEstimate: .assumed(mediumType: nil, usbLinkMbps: 5_000)
        ),
    ]

    /// Sets the app up in `scene` with the demo drives.
    @MainActor
    static func apply(_ scene: DemoScene, to model: AppModel) {
        if let appearance { NSApp.appearance = appearance }
        model.monitor.startDemo(drives: drives)
        model.selectedID = drives[0].id
        guard scene != .choose else { return }

        model.options = EraseOptions(name: "BACKUP", format: .exFAT, security: .zeroPass)
        model.confirmSelectedDrive()
        guard let drive = model.confirmedDrive else { return }

        // An hour and 12 minutes into a zero fill at 180 MB/s.
        let speed = 180_000_000.0
        let elapsed: TimeInterval = 72 * 60
        let written = UInt64(elapsed * speed)
        let total = Double(drive.disk.mediaSize)
        switch scene {
        case .choose, .options:
            break
        case .erasing:
            model.job = .frozen(
                drive: drive, options: model.options, state: .running,
                fraction: 0.01 + 0.94 * Double(written) / total,
                phaseTitle: "Overwriting drive (1 pass)…", statusLine: "Started erase on disk4",
                timeRemaining: (total - Double(written)) / speed, elapsed: elapsed,
                bytesWritten: written, bytesPerSecond: speed
            )
        case .done:
            model.job = .frozen(
                drive: drive, options: model.options, state: .succeeded, fraction: 1,
                phaseTitle: "Finished", elapsed: total / speed + 9 * 60
            )
        }
    }
}

/// Pretends to run an erase step: reports progress for a few seconds and
/// touches nothing. Used only in demo mode and tests.
final class SimulatedStepRunner: EraseStepRunner, @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    private let stepDuration: Duration

    init(stepDuration: Duration = .seconds(3)) {
        self.stepDuration = stepDuration
    }

    private var isStopped: Bool { lock.withLock { stopped } }

    func run(_ step: EraseStep, onOutput: @escaping @Sendable (String) -> Void) async throws -> (status: Int32, output: String) {
        var output = "Started \(step.arguments.first ?? "step") on demo drive\n[ "
        onOutput(output)
        for percent in stride(from: 0, through: 100, by: 10) {
            if isStopped { return (130, output + "\nStopped\n") }
            output += "\(percent)%.."
            onOutput(output)
            try await Task.sleep(for: stepDuration / 10)
        }
        output += " ]\nFinished on demo drive\n"
        onOutput(output)
        return (0, output)
    }

    func stop() { lock.withLock { stopped = true } }
}
#endif
