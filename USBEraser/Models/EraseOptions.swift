import Foundation

enum FileSystemFormat: String, CaseIterable, Identifiable {
    case exFAT, apfs, hfsPlus, fat32

    var id: Self { self }

    var title: String {
        switch self {
        case .exFAT: "ExFAT"
        case .apfs: "APFS"
        case .hfsPlus: "Mac OS Extended (Journaled)"
        case .fat32: "MS-DOS (FAT32)"
        }
    }

    var summary: String {
        switch self {
        case .exFAT: "Works with Mac and Windows."
        case .apfs: "Mac only. Best for macOS 10.13 or later."
        case .hfsPlus: "Mac only. For older Macs."
        case .fat32: "Works almost everywhere. Files up to 4 GB."
        }
    }

    /// Name `diskutil eraseDisk` expects.
    var diskutilName: String {
        switch self {
        case .exFAT: "ExFAT"
        case .apfs: "APFS"
        case .hfsPlus: "JHFS+"
        case .fat32: "FAT32"
        }
    }

    var maxNameLength: Int {
        switch self {
        case .exFAT, .fat32: 11
        case .apfs, .hfsPlus: 255
        }
    }

    var forbiddenNameCharacters: String {
        switch self {
        case .fat32: "\"*/:<>?\\|+,.;=[]"
        case .exFAT: "\"*/:<>?\\|"
        case .apfs, .hfsPlus: ":/"
        }
    }
}

enum EraseSecurity: String, CaseIterable, Identifiable {
    case quick, zeroPass, randomPass, threePass

    var id: Self { self }

    var title: String {
        switch self {
        case .quick: "Quick"
        case .zeroPass: "Zero Fill (1 pass)"
        case .randomPass: "Random Fill (1 pass)"
        case .threePass: "Three Passes"
        }
    }

    var summary: String {
        switch self {
        case .quick: "Makes a new, empty drive but leaves old data on the disk where recovery tools can find it."
        case .zeroPass: "Writes zeros over the whole drive once, then formats it. Good for most needs."
        case .randomPass: "Writes random data over the whole drive once, then formats it."
        case .threePass: "Overwrites the whole drive three times (US DoE method). Takes about three times as long."
        }
    }

    /// `diskutil secureErase` level, or nil for no overwrite.
    var secureEraseLevel: Int? {
        switch self {
        case .quick: nil
        case .zeroPass: 0
        case .randomPass: 1
        case .threePass: 4
        }
    }

    var passCount: Int {
        switch self {
        case .quick: 0
        case .zeroPass, .randomPass: 1
        case .threePass: 3
        }
    }
}

struct EraseStep: Equatable {
    enum Kind: Equatable { case unmount, overwrite, format }

    var kind: Kind
    var title: String
    var arguments: [String]
    /// Share of the overall progress bar.
    var weight: Double
}

struct EraseOptions: Equatable {
    enum StepError: LocalizedError {
        case invalidDevice(String)
        case invalidName(String)
        var errorDescription: String? {
            switch self {
            case .invalidDevice(let name): "“\(name)” isn't a whole-disk identifier."
            case .invalidName(let problem): problem
            }
        }
    }

    var name = "Untitled"
    var format: FileSystemFormat = .exFAT
    var security: EraseSecurity = .zeroPass

    /// Name as it will be written to the new volume.
    var volumeName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty ? "Untitled" : trimmed
        return format == .fat32 ? base.uppercased() : base
    }

    /// A user-facing reason the name can't be used, or nil when it's fine.
    var nameProblem: String? {
        let name = volumeName
        if name.count > format.maxNameLength {
            return "\(format.title) names can be up to \(format.maxNameLength) characters."
        }
        if let bad = name.first(where: { format.forbiddenNameCharacters.contains($0) }) {
            return "Names can't contain “\(bad)” in \(format.title)."
        }
        if format == .fat32, !name.allSatisfy(\.isASCII) {
            return "\(format.title) names can only use plain letters, numbers and spaces."
        }
        return nil
    }

    /// The diskutil commands that erase `bsdName`, in order.
    func steps(for bsdName: String) throws -> [EraseStep] {
        guard DriveFilter.isValidWholeDiskName(bsdName) else { throw StepError.invalidDevice(bsdName) }
        if let problem = nameProblem { throw StepError.invalidName(problem) }
        let device = "/dev/\(bsdName)"

        var steps: [EraseStep] = []
        let overwrites = security.secureEraseLevel != nil
        steps.append(EraseStep(kind: .unmount, title: "Unmounting volumes…",
                               arguments: ["unmountDisk", device], weight: overwrites ? 0.01 : 0.1))
        if let level = security.secureEraseLevel {
            let passes = security.passCount == 1 ? "1 pass" : "\(security.passCount) passes"
            steps.append(EraseStep(kind: .overwrite, title: "Overwriting drive (\(passes))…",
                                   arguments: ["secureErase", String(level), device], weight: 0.94))
        }
        steps.append(EraseStep(kind: .format, title: "Formatting as \(format.title)…",
                               arguments: ["eraseDisk", format.diskutilName, volumeName, "GPT", device],
                               weight: overwrites ? 0.05 : 0.9))
        return steps
    }
}
