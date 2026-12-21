import DiskArbitration
import Foundation
import Observation

/// Watches DiskArbitration and publishes the external USB drives that may be erased.
@Observable
@MainActor
final class DriveMonitor {
    private(set) var drives: [Drive] = []
    private(set) var loadError: String?

    @ObservationIgnored private var session: DASession?
    @ObservationIgnored private var disks: [String: DiskDescription] = [:]
    @ObservationIgnored private var protectedDisks: Set<String> = []
    /// Speed guesses per device, looked up once in the I/O Registry.
    @ObservationIgnored private var speedEstimates: [String: WriteSpeedEstimate] = [:]

    /// Starts (or restarts) watching. DiskArbitration reports every disk
    /// already attached as soon as the callbacks are registered.
    func start() {
        stop()
        disks = [:]
        drives = []
        do {
            protectedDisks = try StartupDisk.load()
            loadError = nil
        } catch {
            loadError = error.localizedDescription
            return
        }

        guard let session = DASessionCreate(kCFAllocatorDefault) else {
            loadError = "Drive Wipe couldn't connect to the macOS disk service."
            return
        }
        let context = Unmanaged.passUnretained(self).toOpaque()
        DARegisterDiskAppearedCallback(session, nil, driveMonitorDiskAppeared, context)
        DARegisterDiskDisappearedCallback(session, nil, driveMonitorDiskDisappeared, context)
        DARegisterDiskDescriptionChangedCallback(session, nil, nil, driveMonitorDiskChanged, context)
        DASessionSetDispatchQueue(session, .main)
        self.session = session
    }

    func stop() {
        if let session { DASessionSetDispatchQueue(session, nil) }
        session = nil
    }

    /// Reads a disk's description straight from macOS, bypassing the cache.
    func freshDescription(bsdName: String) -> DiskDescription? {
        #if DEBUG
        if isDemo { return drives.first { $0.id == bsdName }?.disk }
        #endif
        guard let session = session ?? DASessionCreate(kCFAllocatorDefault),
              let disk = DADiskCreateFromBSDName(kCFAllocatorDefault, session, bsdName)
        else { return nil }
        return DiskDescription(disk: disk)
    }

    func isEligible(_ disk: DiskDescription) -> Bool {
        loadError == nil && DriveFilter.isEligible(disk, protectedWholeDisks: protectedDisks)
    }

    #if DEBUG
    /// Demo mode: show these drives instead of watching DiskArbitration.
    @ObservationIgnored private(set) var isDemo = false

    func startDemo(drives demoDrives: [Drive]) {
        stop()
        isDemo = true
        loadError = nil
        protectedDisks = ["disk0", "disk3"]
        drives = demoDrives.filter { isEligible($0.disk) }
    }

    func removeDemoDrive(id: String) {
        guard isDemo else { return }
        drives.removeAll { $0.id == id }
    }
    #endif

    fileprivate func update(_ disk: DADisk) {
        guard let description = DiskDescription(disk: disk) else { return }
        disks[description.bsdName] = description
        rebuild()
    }

    fileprivate func remove(_ disk: DADisk) {
        guard let cName = DADiskGetBSDName(disk) else { return }
        disks[String(cString: cName)] = nil
        rebuild()
    }

    private func speedEstimate(for disk: DiskDescription) -> WriteSpeedEstimate {
        let key = "\(disk.bsdName)|\(disk.devicePath ?? "")"
        if let cached = speedEstimates[key] { return cached }
        let estimate = WriteSpeedEstimate.assumed(
            mediumType: DiskActivity.mediumType(bsdName: disk.bsdName),
            usbLinkMbps: DiskActivity.usbLinkMbps(bsdName: disk.bsdName)
        )
        speedEstimates[key] = estimate
        return estimate
    }

    private func rebuild() {
        let all = Array(disks.values)
        var newDrives: [Drive] = []
        for whole in all where isEligible(whole) {
            // Partitions and APFS volumes share the physical device path.
            let mounted: [DiskDescription] = all.filter { disk in
                disk.devicePath == whole.devicePath && disk.volumePath != nil
            }
            let volumes: [Drive.Volume] = mounted
                .sorted { $0.bsdName.localizedStandardCompare($1.bsdName) == .orderedAscending }
                .map { Drive.Volume(name: $0.volumeName ?? "Untitled", url: $0.volumePath) }
            newDrives.append(Drive(disk: whole, volumes: volumes, speedEstimate: speedEstimate(for: whole)))
        }
        newDrives.sort { $0.id.localizedStandardCompare($1.id) == .orderedAscending }

        if newDrives != drives { drives = newDrives }
    }
}

// DiskArbitration needs plain C callbacks. The session runs on the main queue.

private func monitor(from context: UnsafeMutableRawPointer?) -> DriveMonitor? {
    guard let context else { return nil }
    return Unmanaged<DriveMonitor>.fromOpaque(context).takeUnretainedValue()
}

private func driveMonitorDiskAppeared(_ disk: DADisk, _ context: UnsafeMutableRawPointer?) {
    guard let monitor = monitor(from: context) else { return }
    MainActor.assumeIsolated { monitor.update(disk) }
}

private func driveMonitorDiskDisappeared(_ disk: DADisk, _ context: UnsafeMutableRawPointer?) {
    guard let monitor = monitor(from: context) else { return }
    MainActor.assumeIsolated { monitor.remove(disk) }
}

private func driveMonitorDiskChanged(_ disk: DADisk, _ keys: CFArray, _ context: UnsafeMutableRawPointer?) {
    guard let monitor = monitor(from: context) else { return }
    MainActor.assumeIsolated { monitor.update(disk) }
}
