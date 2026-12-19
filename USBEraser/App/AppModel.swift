import Foundation
import Observation

struct AppAlert: Identifiable {
    let id = UUID()
    var title: String
    var message: String
}

@Observable
@MainActor
final class AppModel {
    let monitor = DriveMonitor()

    var selectedID: String?
    var options = EraseOptions()
    var job: EraseJob?
    var isConfirmingErase = false
    private(set) var isEjecting = false
    var alert: AppAlert?

    var drives: [Drive] { monitor.drives }

    var selectedDrive: Drive? {
        drives.first { $0.id == selectedID } ?? drives.first
    }

    var isErasing: Bool { job?.isRunning ?? false }
    var isBusy: Bool { job != nil || isEjecting }

    var canErase: Bool {
        guard let drive = selectedDrive else { return false }
        return !isBusy && drive.disk.isWritable && options.nameProblem == nil
    }

    var canEject: Bool { selectedDrive != nil && !isBusy }

    func start() { monitor.start() }

    func refresh() {
        guard !isBusy else { return }
        monitor.start()
    }

    func requestErase() {
        guard canErase else { return }
        isConfirmingErase = true
    }

    func confirmErase(of drive: Drive) {
        isConfirmingErase = false
        guard canErase, drives.contains(drive) else { return }

        let original = drive.fingerprint
        let monitor = monitor
        let job = EraseJob(drive: drive, options: options) { isFirstStep in
            // Look the disk up again by name and make sure it's the same,
            // still-external drive the user confirmed.
            guard let now = monitor.freshDescription(bsdName: drive.id), monitor.isEligible(now) else {
                throw EraseError.driveChanged
            }
            let current = DriveFingerprint(now)
            let same = isFirstStep ? current == original : current.isSameDevice(as: original)
            guard same else { throw EraseError.driveChanged }
        }
        self.job = job
        job.start()
    }

    func finishJob() {
        guard !isErasing else { return }
        job = nil
    }

    func ejectSelected() {
        guard canEject, let drive = selectedDrive else { return }
        Task { await eject(drive) }
    }

    func eject(_ drive: Drive) async {
        guard DriveFilter.isValidWholeDiskName(drive.id) else { return }
        isEjecting = true
        defer { isEjecting = false }
        let result = await DiskUtil.run(["eject", "/dev/\(drive.id)"])
        if result.status != 0 {
            alert = AppAlert(
                title: "Couldn't Eject “\(drive.displayName)”",
                message: DiskutilOutput.errorSummary(output: result.output, status: result.status)
                    + "\n\nQuit any apps that are using the drive, then try again."
            )
        }
    }
}
