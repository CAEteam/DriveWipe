import Foundation
import Testing
@testable import USBEraser

private func usbStick(_ bsd: String = "disk4") -> DiskDescription {
    DiskDescription(
        bsdName: bsd, isWhole: true, isInternal: false, deviceProtocol: "USB",
        deviceVendor: "SanDisk", deviceModel: "Cruzer Glide",
        devicePath: "IOService:/AppleARMPE/usb-drd1@2280000/USB3.0 Hub@01100000/Cruzer Glide@01110000",
        mediaPath: "IODeviceTree:/usb-drd1@2280000/Cruzer Glide@01110000/@0:0",
        mediaName: "SanDisk Cruzer Glide Media", mediaContent: "GUID_partition_scheme",
        mediaSize: 32_000_000_000, mediaUUID: "11111111-2222-3333-4444-555555555555"
    )
}

private let boot: Set<String> = ["disk0", "disk3"]

struct DriveFilterTests {
    @Test func usbWholeDiskIsShown() {
        #expect(DriveFilter.isEligible(usbStick(), protectedWholeDisks: boot))
    }

    @Test func internalDiskIsHidden() {
        var disk = usbStick("disk0")
        disk.isInternal = true
        disk.deviceProtocol = "Apple Fabric"
        #expect(!DriveFilter.isEligible(disk, protectedWholeDisks: []))
    }

    @Test func missingInternalFlagIsTreatedAsInternal() {
        var disk = usbStick()
        disk.isInternal = nil
        #expect(!DriveFilter.isEligible(disk, protectedWholeDisks: boot))
    }

    @Test func nonUSBExternalIsHidden() {
        for proto in ["Thunderbolt", "PCI-Express", "SATA", nil] as [String?] {
            var disk = usbStick()
            disk.deviceProtocol = proto
            #expect(!DriveFilter.isEligible(disk, protectedWholeDisks: boot))
        }
    }

    @Test func diskImageIsHidden() {
        var disk = usbStick()
        disk.deviceModel = "Disk Image"
        disk.deviceProtocol = "Virtual Interface"
        #expect(!DriveFilter.isEligible(disk, protectedWholeDisks: boot))
    }

    @Test func diskImageClaimingUSBIsStillHidden() {
        var disk = usbStick()
        disk.deviceModel = "Disk Image"
        #expect(!DriveFilter.isEligible(disk, protectedWholeDisks: boot))
    }

    @Test func apfsContainerOnUSBIsHidden() {
        var disk = usbStick("disk5")
        disk.mediaName = "AppleAPFSMedia"
        disk.mediaPath = "IOService:/…/Cruzer Glide Media/IOGUIDPartitionScheme/Container@2/AppleAPFSContainerScheme/AppleAPFSMedia"
        #expect(!DriveFilter.isEligible(disk, protectedWholeDisks: boot))
    }

    @Test func partitionIsHidden() {
        var disk = usbStick("disk4s1")
        disk.isWhole = false
        #expect(!DriveFilter.isEligible(disk, protectedWholeDisks: boot))
    }

    @Test func externalStartupDiskIsHidden() {
        #expect(!DriveFilter.isEligible(usbStick("disk3"), protectedWholeDisks: boot))
    }

    @Test func emptyMediaIsHidden() {
        var disk = usbStick()
        disk.mediaSize = 0
        #expect(!DriveFilter.isEligible(disk, protectedWholeDisks: boot))
    }

    @Test func unexpectedNameIsHidden() {
        #expect(!DriveFilter.isEligible(usbStick("disk4 ; rm"), protectedWholeDisks: boot))
    }

    @Test(arguments: [
        ("disk0s2", "disk0"), ("/dev/disk3s1s1", "disk3"), ("disk12", "disk12"),
    ])
    func wholeDiskName(identifier: String, expected: String) {
        #expect(DriveFilter.wholeDiskName(of: identifier) == expected)
    }

    @Test func wholeDiskNameRejectsJunk() {
        #expect(DriveFilter.wholeDiskName(of: "Macintosh HD") == nil)
    }

    @Test func fingerprintSurvivesNewPartitionMap() {
        let before = DriveFingerprint(usbStick())
        var erased = usbStick()
        erased.mediaUUID = nil
        #expect(before != DriveFingerprint(erased))
        #expect(before.isSameDevice(as: DriveFingerprint(erased)))

        var other = usbStick()
        other.devicePath = "IOService:/elsewhere"
        #expect(!before.isSameDevice(as: DriveFingerprint(other)))
    }
}

struct StartupDiskTests {
    @Test func readsPhysicalStores() throws {
        let info: [String: Any] = [
            "DeviceIdentifier": "disk3s1s1",
            "ParentWholeDisk": "disk3",
            "APFSPhysicalStores": [["APFSPhysicalStore": "disk0s2"]],
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        #expect(try StartupDisk.protectedWholeDisks(fromInfoPlist: data) == ["disk0", "disk3"])
    }

    @Test func emptyInfoFails() throws {
        let data = try PropertyListSerialization.data(fromPropertyList: [String: Any](), format: .xml, options: 0)
        #expect(throws: StartupDisk.LoadError.self) {
            try StartupDisk.protectedWholeDisks(fromInfoPlist: data)
        }
    }

    @Test func thisMacHasAProtectedStartupDisk() throws {
        #expect(try !StartupDisk.load().isEmpty)
    }
}
