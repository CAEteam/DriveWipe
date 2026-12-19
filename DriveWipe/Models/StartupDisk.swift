import Foundation

/// Finds the physical disks behind the running system, so they are never
/// offered even when macOS was started from an external USB drive.
enum StartupDisk {
    enum LoadError: LocalizedError {
        case unreadable
        var errorDescription: String? {
            "Drive Wipe couldn't identify the startup disk, so it won't list any drives."
        }
    }

    static func protectedWholeDisks(fromInfoPlist data: Data) throws -> Set<String> {
        guard let info = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { throw LoadError.unreadable }

        var identifiers: [String] = []
        identifiers += [info["DeviceIdentifier"], info["ParentWholeDisk"]].compactMap { $0 as? String }
        if let stores = info["APFSPhysicalStores"] as? [[String: Any]] {
            identifiers += stores.compactMap { $0["APFSPhysicalStore"] as? String }
        }
        let disks = Set(identifiers.compactMap(DriveFilter.wholeDiskName(of:)))
        guard !disks.isEmpty else { throw LoadError.unreadable }
        return disks
    }

    static func load() throws -> Set<String> {
        let result = DiskUtil.runSync(["info", "-plist", "/"])
        guard result.status == 0 else { throw LoadError.unreadable }
        return try protectedWholeDisks(fromInfoPlist: result.output)
    }
}
