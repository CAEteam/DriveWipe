import Foundation

/// Reads diskutil's terminal output, e.g.
/// `Started erase on disk4` … `[ / 0%..10%..20%.. ]` … `Finished erase on disk4`.
enum DiskutilOutput {
    static func latestPercent(in text: String) -> Double? {
        guard let last = text.matches(of: #/(\d{1,3}(?:\.\d+)?)%/#).last,
              let value = Double(last.output.1)
        else { return nil }
        return min(max(value, 0), 100)
    }

    /// Readable lines with spinners, progress bars and control characters removed.
    static func lines(in text: String) -> [String] {
        let cleaned = String(text.unicodeScalars.filter { scalar in
            scalar == "\n" || scalar == "\r" || !CharacterSet.controlCharacters.contains(scalar)
        })
        return cleaned
            .split(whereSeparator: { $0 == "\n" || $0 == "\r" || $0 == "\r\n" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("[") }
    }

    static func latestStatusLine(in text: String) -> String? {
        lines(in: text).last
    }

    static func errorSummary(output: String, status: Int32) -> String {
        let all = lines(in: output)
        let errors = all.filter { $0.localizedCaseInsensitiveContains("error") || $0.localizedCaseInsensitiveContains("failed") }
        let chosen = errors.isEmpty ? Array(all.suffix(2)) : Array(errors.suffix(2))
        return chosen.isEmpty ? "diskutil stopped with code \(status)." : chosen.joined(separator: "\n")
    }
}
