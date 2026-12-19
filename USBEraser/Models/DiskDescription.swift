import DiskArbitration
import Foundation

/// Plain-value copy of a DiskArbitration description, so the filtering
/// rules can be tested without real hardware.
struct DiskDescription: Equatable, Sendable {
    var bsdName: String
    var isWhole = false
    /// `nil` when DiskArbitration did not report it. Treated as internal.
    var isInternal: Bool?
    var deviceProtocol: String?
    var deviceVendor: String?
    var deviceModel: String?
    var devicePath: String?
    var mediaPath: String?
    var mediaName: String?
    var mediaContent: String?
    var mediaSize: Int64 = 0
    var mediaUUID: String?
    var isWritable = true
    var volumeName: String?
    var volumePath: URL?
}

extension DiskDescription {
    init?(raw: [String: Any]) {
        func string(_ key: CFString) -> String? {
            (raw[key as String] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func bool(_ key: CFString) -> Bool? { raw[key as String] as? Bool }

        guard let bsd = string(kDADiskDescriptionMediaBSDNameKey) else { return nil }
        bsdName = bsd
        isWhole = bool(kDADiskDescriptionMediaWholeKey) ?? false
        isInternal = bool(kDADiskDescriptionDeviceInternalKey)
        deviceProtocol = string(kDADiskDescriptionDeviceProtocolKey)
        deviceVendor = string(kDADiskDescriptionDeviceVendorKey)
        deviceModel = string(kDADiskDescriptionDeviceModelKey)
        devicePath = string(kDADiskDescriptionDevicePathKey)
        mediaPath = string(kDADiskDescriptionMediaPathKey)
        mediaName = string(kDADiskDescriptionMediaNameKey)
        mediaContent = string(kDADiskDescriptionMediaContentKey)
        mediaSize = (raw[kDADiskDescriptionMediaSizeKey as String] as? NSNumber)?.int64Value ?? 0
        if let value = raw[kDADiskDescriptionMediaUUIDKey as String] {
            let ref = value as CFTypeRef
            if CFGetTypeID(ref) == CFUUIDGetTypeID() {
                mediaUUID = CFUUIDCreateString(nil, (ref as! CFUUID)) as String
            }
        }
        isWritable = bool(kDADiskDescriptionMediaWritableKey) ?? false
        volumeName = string(kDADiskDescriptionVolumeNameKey)
        volumePath = raw[kDADiskDescriptionVolumePathKey as String] as? URL
    }

    init?(disk: DADisk) {
        guard let raw = DADiskCopyDescription(disk) as? [String: Any] else { return nil }
        self.init(raw: raw)
    }
}
