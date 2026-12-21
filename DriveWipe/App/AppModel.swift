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
    /// Step 1 is done once the user confirms a drive; steps 2 and 3 unlock.
    private(set) var confirmedDriveID: String?
    @ObservationIgnored private var confirmedFingerprint: DriveFingerprint?
    var options = EraseOptions()
    var job: EraseJob?
    var isConfirmingErase = false
    private(set) var isEjecting = false
    /// Name of the drive just ejected, shown until another drive appears.
    private(set) var lastEjectedName: String?
    @ObservationIgnored private var knownDriveIDs: Set<String> = []
    var alert: AppAlert?

    var drives: [Drive] { monitor.drives }

    var selectedDrive: Drive? {
        drives.first { $0.id == selectedID } ?? drives.first
    }

    var isErasing: Bool { job?.isRunning ?? false }
    var isBusy: Bool { job != nil || isEjecting }

    var confirmedDrive: Drive? {
        guard let id = confirmedDriveID else { return nil }
        return drives.first { $0.id == id }
    }

    var isDriveConfirmed: Bool { confirmedDrive != nil || job != nil }

    var canConfirmDrive: Bool {
        guard let drive = selectedDrive else { return false }
        return confirmedDriveID == nil && !isBusy && drive.disk.isWritable
    }

    var canErase: Bool {
        guard let drive = confirmedDrive else { return false }
        return !isBusy && drive.disk.isWritable && options.nameProblem == nil
    }

    /// The drive Eject acts on: the one just erased, else the confirmed one.
    var ejectTarget: Drive? {
        if let job, !job.isRunning { return job.drive }
        return confirmedDrive
    }

    var canEject: Bool { ejectTarget != nil && !isErasing && !isEjecting }

    func start() {
        #if DEBUG
        if let scene = DemoMode.scene {
            DemoMode.apply(scene, to: self)
            return
        }
        #endif
        monitor.start()
    }

    func refresh() {
        guard !isBusy else { return }
        confirmedDriveID = nil
        #if DEBUG
        if monitor.isDemo {
            monitor.startDemo(drives: DemoMode.drives)
            return
        }
        #endif
        monitor.start()
    }

    func confirmSelectedDrive() {
        guard canConfirmDrive, let drive = selectedDrive else { return }
        selectedID = drive.id
        lastEjectedName = nil
        confirmedDriveID = drive.id
        confirmedFingerprint = drive.fingerprint
    }

    func changeDrive() {
        guard !isBusy else { return }
        confirmedDriveID = nil
    }

    /// Keeps the selection valid and drops the confirmation if the drive
    /// is unplugged or replaced. Called whenever the drive list changes.
    func drivesDidChange() {
        // A newly connected drive starts a fresh round, so drop the notice.
        let ids = Set(drives.map(\.id))
        if !ids.subtracting(knownDriveIDs).isEmpty { lastEjectedName = nil }
        knownDriveIDs = ids
        if !drives.contains(where: { $0.id == selectedID }) {
            selectedID = drives.first?.id
        }
        guard job == nil, let id = confirmedDriveID else { return }
        if drives.first(where: { $0.id == id })?.fingerprint != confirmedFingerprint {
            confirmedDriveID = nil
        }
    }

    func requestErase() {
        guard canErase else { return }
        isConfirmingErase = true
    }

    func confirmErase(of drive: Drive) {
        isConfirmingErase = false
        guard canErase, drive == confirmedDrive else { return }

        let original = drive.fingerprint
        let monitor = monitor
        var makeRunner: () -> EraseStepRunner = { DiskutilStepRunner() }
        #if DEBUG
        if monitor.isDemo { makeRunner = { SimulatedStepRunner() } }
        #endif
        let job = EraseJob(drive: drive, options: options, makeRunner: makeRunner) { isFirstStep in
            // Look the disk up again by name and make sure it's the same,
            // still-external drive the user confirmed.
            guard let now = monitor.freshDescription(bsdName: drive.id), monitor.isEligible(now) else {
                throw EraseError.driveChanged
            }
            let current = DriveFingerprint(now)
            let same = isFirstStep ? current == original : current.isSameDevice(as: original)
            guard same else { throw EraseError.driveChanged }
        }
        #if DEBUG
        // Demo drives aren't real, so never read a real disk's counters.
        if monitor.isDemo { job.readBytesWritten = { _ in nil } }
        #endif
        self.job = job
        job.start()
    }

    func finishJob() {
        guard !isErasing else { return }
        job = nil
        // The drive has changed (new partition map), so start again at step 1.
        confirmedDriveID = nil
    }

    func ejectDrive() {
        guard canEject, let drive = ejectTarget else { return }
        if job != nil { finishJob() }
        Task { await eject(drive) }
    }

    func eject(_ drive: Drive) async {
        guard DriveFilter.isValidWholeDiskName(drive.id) else { return }
        isEjecting = true
        defer { isEjecting = false }
        #if DEBUG
        if monitor.isDemo {
            try? await Task.sleep(for: .milliseconds(600))
            monitor.removeDemoDrive(id: drive.id)
            confirmedDriveID = nil
            lastEjectedName = drive.displayName
            return
        }
        #endif
        let result = await DiskUtil.run(["eject", "/dev/\(drive.id)"])
        if result.status == 0 {
            confirmedDriveID = nil
            lastEjectedName = drive.displayName
        } else {
            alert = AppAlert(
                title: "Couldn't Eject “\(drive.displayName)”",
                message: DiskutilOutput.errorSummary(output: result.output, status: result.status)
                    + "\n\nQuit any apps that are using the drive, then try again."
            )
        }
    }
}
