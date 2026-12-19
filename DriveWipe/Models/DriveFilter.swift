import Foundation

/// The single place that decides whether a disk may be shown (and erased).
/// Every rule fails closed: a missing or unexpected value excludes the disk.
enum DriveFilter {
    static func isEligible(_ disk: DiskDescription, protectedWholeDisks: Set<String>) -> Bool {
        guard disk.isWhole else { return false }
        guard disk.isInternal == false else { return false }
        guard disk.deviceProtocol?.caseInsensitiveCompare("USB") == .orderedSame else { return false }
        guard !isVirtual(disk), !isSynthesized(disk) else { return false }
        guard isValidWholeDiskName(disk.bsdName) else { return false }
        guard !protectedWholeDisks.contains(disk.bsdName) else { return false }
        guard disk.mediaSize > 0 else { return false }
        return true
    }

    /// Mounted disk images (.dmg, .iso) and other virtual devices.
    static func isVirtual(_ disk: DiskDescription) -> Bool {
        disk.deviceModel == "Disk Image"
            || (disk.deviceProtocol?.localizedCaseInsensitiveContains("virtual") ?? false)
    }

    /// APFS containers and similar "whole" disks built on top of a partition.
    /// They inherit the physical device's keys, so check where the media sits.
    static func isSynthesized(_ disk: DiskDescription) -> Bool {
        let path = disk.mediaPath ?? ""
        return path.contains("PartitionScheme")
            || path.contains("ContainerScheme")
            || disk.mediaName == "AppleAPFSMedia"
    }

    static func isValidWholeDiskName(_ name: String) -> Bool {
        name.wholeMatch(of: #/disk[0-9]+/#) != nil
    }

    /// "disk0s2", "/dev/disk3s1s1" → "disk0", "disk3".
    static func wholeDiskName(of identifier: String) -> String? {
        let trimmed = identifier.hasPrefix("/dev/") ? String(identifier.dropFirst(5)) : identifier
        guard let match = trimmed.prefixMatch(of: #/disk[0-9]+/#) else { return nil }
        return String(match.output)
    }
}
