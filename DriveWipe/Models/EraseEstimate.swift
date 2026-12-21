import Foundation

/// The write speed used for estimates before an erase starts.
struct WriteSpeedEstimate: Equatable {
    var bytesPerSecond: Double
    /// Plain words for what the guess is based on, e.g. "a hard drive on USB 3".
    var basis: String
    /// False when nothing was known about the drive and a default was used.
    var isInformed: Bool

    static let unknown = WriteSpeedEstimate(bytesPerSecond: 100_000_000, basis: "a typical USB drive", isInformed: false)

    /// A speed from the drive type and the USB link: the lower of the two limits.
    static func assumed(mediumType: String?, usbLinkMbps: Int?) -> WriteSpeedEstimate {
        let media: (speed: Double, name: String)? = switch mediumType {
        case "Rotational": (180_000_000, "a hard drive")
        case "Solid State": (350_000_000, "an SSD")
        default: nil
        }
        // About 80% of the raw link rate is usable.
        let link: (speed: Double, name: String)? = usbLinkMbps.map { mbps in
            let name = switch mbps {
            case ..<1_000: "USB 2"
            case ..<10_000: "USB 3"
            default: "fast USB 3"
            }
            return (Double(mbps) * 1_000_000 / 8 * 0.8, name)
        }

        switch (media, link) {
        case let (media?, link?):
            return WriteSpeedEstimate(bytesPerSecond: min(media.speed, link.speed),
                                      basis: "\(media.name) on \(link.name)", isInformed: true)
        case let (media?, nil):
            return WriteSpeedEstimate(bytesPerSecond: media.speed, basis: media.name, isInformed: true)
        case let (nil, link?):
            return WriteSpeedEstimate(bytesPerSecond: min(link.speed, unknown.bytesPerSecond),
                                      basis: "a drive on \(link.name)", isInformed: true)
        case (nil, nil):
            return unknown
        }
    }

    var speedText: String { EraseEstimate.speed(bytesPerSecond) }
}

enum EraseEstimate {
    /// Seconds to overwrite `size` bytes with `security`, or nil for Quick.
    static func overwriteSeconds(_ security: EraseSecurity, size: Int64, speed: WriteSpeedEstimate) -> TimeInterval? {
        guard security.passCount > 0, speed.bytesPerSecond > 0, size > 0 else { return nil }
        return Double(size) * Double(security.passCount) / speed.bytesPerSecond
    }

    /// Short label for an option, e.g. "About 28 hours" or "Under a minute".
    static func label(_ security: EraseSecurity, size: Int64, speed: WriteSpeedEstimate) -> String {
        guard let seconds = overwriteSeconds(security, size: size, speed: speed) else { return "Under a minute" }
        return roughly(seconds).capitalizedFirst
    }

    /// "under a minute", "about 12 minutes", "about 3 hours 20 minutes",
    /// "about 28 hours", "about 2.5 days".
    static func roughly(_ seconds: TimeInterval) -> String {
        switch seconds {
        case ..<60:
            return "under a minute"
        case ..<3_600:
            let minutes = max(1, Int((seconds / 60).rounded()))
            return "about \(minutes) \(minutes == 1 ? "minute" : "minutes")"
        case ..<(10 * 3_600):
            let totalMinutes = Int((seconds / 60 / 10).rounded()) * 10
            let hours = totalMinutes / 60, minutes = totalMinutes % 60
            let hourText = "\(hours) \(hours == 1 ? "hour" : "hours")"
            return minutes == 0 ? "about \(hourText)" : "about \(hourText) \(minutes) minutes"
        case ..<(48 * 3_600):
            return "about \(Int((seconds / 3_600).rounded())) hours"
        default:
            let days = (seconds / 86_400 * 2).rounded() / 2
            let text = days == days.rounded() ? String(Int(days)) : String(format: "%.1f", days)
            return "about \(text) days"
        }
    }

    /// A running clock: "4:07", "1:02:09", "26:14:03".
    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let hours = total / 3_600, minutes = total % 3_600 / 60, secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }

    static func speed(_ bytesPerSecond: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytesPerSecond), countStyle: .file) + "/s"
    }

    static func bytes(_ count: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: count), countStyle: .file)
    }
}

/// Measures write speed over a sliding window and notices when writing stops.
struct ThroughputTracker {
    private var samples: [(time: TimeInterval, bytes: UInt64)] = []
    private var lastChange: TimeInterval?
    let window: TimeInterval

    init(window: TimeInterval = 30) {
        self.window = window
    }

    mutating func add(time: TimeInterval, bytes: UInt64) {
        if let last = samples.last {
            if bytes != last.bytes { lastChange = time }
        } else {
            lastChange = time
        }
        samples.append((time, bytes))
        while samples.count > 2, let first = samples.first, time - first.time > window {
            samples.removeFirst()
        }
    }

    /// Average speed across the window, once a few seconds have been measured.
    var bytesPerSecond: Double? {
        guard let first = samples.first, let last = samples.last,
              last.time - first.time >= 4, last.bytes >= first.bytes
        else { return nil }
        return Double(last.bytes - first.bytes) / (last.time - first.time)
    }

    /// How long the byte count has stayed the same.
    func stalledFor(now: TimeInterval) -> TimeInterval {
        guard let lastChange else { return 0 }
        return max(0, now - lastChange)
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
