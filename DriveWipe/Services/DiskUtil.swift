import Darwin
import Foundation

enum DiskUtil {
    static let executable = URL(fileURLWithPath: "/usr/sbin/diskutil")

    /// Runs diskutil and waits. Use for short commands only.
    static func runSync(_ arguments: [String]) -> (status: Int32, output: Data) {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch { return (-1, Data()) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, data)
    }

    static func run(_ arguments: [String]) async -> (status: Int32, output: String) {
        await Task.detached {
            let result = runSync(arguments)
            return (result.status, String(decoding: result.output, as: UTF8.self))
        }.value
    }
}

/// Runs diskutil attached to a pseudo-terminal. diskutil only prints live
/// progress when its output is a terminal.
final class StreamingProcess: @unchecked Sendable {
    enum LaunchError: LocalizedError {
        case noTerminal
        var errorDescription: String? { "Couldn't start diskutil." }
    }

    private let process = Process()

    func run(arguments: [String], onOutput: @escaping @Sendable (String) -> Void) async throws -> (status: Int32, output: String) {
        var primary: Int32 = -1
        var secondary: Int32 = -1
        guard openpty(&primary, &secondary, nil, nil, nil) == 0 else { throw LaunchError.noTerminal }

        let secondaryHandle = FileHandle(fileDescriptor: secondary, closeOnDealloc: true)
        process.executableURL = DiskUtil.executable
        process.arguments = arguments
        process.standardOutput = secondaryHandle
        process.standardError = secondaryHandle
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            close(primary)
            throw error
        }
        // The child keeps its own copy; closing ours lets reads end when it exits.
        try? secondaryHandle.close()

        let process = self.process
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                var collected = Data()
                var buffer = [UInt8](repeating: 0, count: 4096)
                while true {
                    let count = read(primary, &buffer, buffer.count)
                    if count > 0 {
                        collected.append(contentsOf: buffer[0..<count])
                        onOutput(String(decoding: collected, as: UTF8.self))
                    } else if count < 0 && errno == EINTR {
                        continue
                    } else {
                        break
                    }
                }
                close(primary)
                process.waitUntilExit()
                continuation.resume(returning: (process.terminationStatus, String(decoding: collected, as: UTF8.self)))
            }
        }
    }

    /// Asks diskutil to stop, then forces it if it hasn't after a few seconds.
    func stop() {
        guard process.isRunning else { return }
        process.interrupt()
        DispatchQueue.global().asyncAfter(deadline: .now() + 5) { [process] in
            if process.isRunning { process.terminate() }
        }
    }
}
