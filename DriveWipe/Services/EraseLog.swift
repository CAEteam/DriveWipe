import Foundation

struct EraseLogEntry: Identifiable, Equatable {
    let id = UUID()
    let date: Date
    let text: String
    let isProblem: Bool
}

/// Appends an erase's log to ~/Library/Logs/Drive Wipe/<date> <disk>.log,
/// so it can be read in Console or Finder even after the app quits.
final class EraseLogFile {
    let url: URL
    private let handle: FileHandle

    init?(driveID: String, date: Date = Date()) {
        let folder = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/Drive Wipe", isDirectory: true)
        let stamp = date.formatted(.iso8601.year().month().day().dateSeparator(.dash)
            .time(includingFractionalSeconds: false).timeSeparator(.omitted))
        let url = folder.appendingPathComponent("\(stamp) \(driveID).log")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            guard FileManager.default.createFile(atPath: url.path, contents: nil) else { return nil }
            handle = try FileHandle(forWritingTo: url)
        } catch {
            return nil
        }
        self.url = url
    }

    func write(_ entry: EraseLogEntry) {
        let time = entry.date.formatted(.iso8601.time(includingFractionalSeconds: false))
        let line = "\(time)\(entry.isProblem ? " !" : "")  \(entry.text)\n"
        try? handle.write(contentsOf: Data(line.utf8))
    }

    deinit { try? handle.close() }
}
