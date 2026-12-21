import Foundation
import IOKit

/// Reads live facts about a disk from the I/O Registry. No admin rights needed.
enum DiskActivity {
    /// Total bytes written to the disk since it was attached
    /// (IOBlockStorageDriver "Statistics" → "Bytes (Write)").
    static func bytesWritten(bsdName: String) -> UInt64? {
        guard let stats = searchParents(of: bsdName, key: "Statistics") as? [String: Any] else { return nil }
        return (stats["Bytes (Write)"] as? NSNumber)?.uint64Value
    }

    /// "Rotational" or "Solid State", when the drive reports it.
    static func mediumType(bsdName: String) -> String? {
        guard let traits = searchParents(of: bsdName, key: "Device Characteristics") as? [String: Any] else { return nil }
        return traits["Medium Type"] as? String
    }

    /// The USB link speed in megabits per second, when the drive reports it.
    static func usbLinkMbps(bsdName: String) -> Int? {
        guard let value = searchParents(of: bsdName, key: "USBSpeed") as? NSNumber
                ?? searchParents(of: bsdName, key: "Device Speed") as? NSNumber
        else { return nil }
        // IOUSBHostDevice speed codes.
        switch value.intValue {
        case 0: return 1         // low speed
        case 1: return 12        // full speed
        case 2: return 480       // USB 2
        case 3: return 5_000     // USB 3 Gen 1
        case 4: return 10_000    // USB 3 Gen 2
        case 5: return 20_000    // USB 3 Gen 2x2
        default: return nil
        }
    }

    /// Looks up `key` on the disk's IOMedia or any of its parents.
    private static func searchParents(of bsdName: String, key: String) -> Any? {
        guard DriveFilter.isValidWholeDiskName(bsdName),
              let matching = IOBSDNameMatching(kIOMainPortDefault, 0, bsdName)
        else { return nil }
        let media = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard media != 0 else { return nil }
        defer { IOObjectRelease(media) }
        return IORegistryEntrySearchCFProperty(
            media, kIOServicePlane, key as CFString, kCFAllocatorDefault,
            IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        )
    }
}
