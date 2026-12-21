import Foundation

/// Identity used to make sure the disk being erased is the one the user picked.
struct DriveFingerprint: Equatable {
    var devicePath: String?
    var mediaSize: Int64
    var mediaUUID: String?

    init(_ disk: DiskDescription) {
        devicePath = disk.devicePath
        mediaSize = disk.mediaSize
        mediaUUID = disk.mediaUUID
    }

    /// Same physical device, ignoring the partition-map UUID that an erase changes.
    func isSameDevice(as other: DriveFingerprint) -> Bool {
        devicePath != nil && devicePath == other.devicePath && mediaSize == other.mediaSize
    }
}

struct Drive: Identifiable, Equatable {
    struct Volume: Hashable {
        var name: String
        var url: URL?
    }

    let disk: DiskDescription
    var volumes: [Volume]
    /// Assumed write speed, for time estimates before erasing.
    var speedEstimate: WriteSpeedEstimate = .unknown

    var id: String { disk.bsdName }
    var fingerprint: DriveFingerprint { DriveFingerprint(disk) }

    var modelText: String {
        let parts = [disk.deviceVendor, disk.deviceModel]
            .compactMap { $0?.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if !parts.isEmpty { return parts.joined(separator: " ") }
        return disk.mediaName ?? "USB Drive"
    }

    var displayName: String {
        if let name = volumes.first?.name, !name.isEmpty { return name }
        return modelText
    }

    var capacityText: String {
        ByteCountFormatter.string(fromByteCount: disk.mediaSize, countStyle: .file)
    }

    var partitionMapText: String {
        switch disk.mediaContent {
        case "GUID_partition_scheme": "GUID Partition Map"
        case "FDisk_partition_scheme": "Master Boot Record"
        case "Apple_partition_scheme": "Apple Partition Map"
        case nil, "": "None"
        case let other?: other
        }
    }

    /// Space used across mounted volumes, if macOS can tell us.
    var usedBytes: Int64? {
        var used: Int64 = 0
        var found = false
        for volume in volumes {
            guard let url = volume.url,
                  let values = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]),
                  let total = values.volumeTotalCapacity,
                  let free = values.volumeAvailableCapacity
            else { continue }
            used += Int64(total - free)
            found = true
        }
        return found ? used : nil
    }
}
