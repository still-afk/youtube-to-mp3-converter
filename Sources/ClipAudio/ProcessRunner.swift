import Foundation
import ClipCore

/// Pipe readers run independently so neither stdout nor stderr can fill and deadlock.
final class ProcessRunner: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var cancelled = false

    func cancel() {
        lock.lock()
        cancelled = true
        let current = process
        lock.unlock()
        guard let current, current.isRunning else { return }
        current.interrupt()
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
            if current.isRunning { current.terminate() }
        }
    }

    private func launch(_ candidate: Process) throws {
        lock.lock()
        defer { lock.unlock() }
        if cancelled { throw CancellationError() }
        process = candidate
        try candidate.run()
    }

    private func finish() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        process = nil
        return cancelled
    }

    func run(executable: URL, arguments: [String], environment: [String: String],
             onOutput: @escaping @Sendable (String) -> Void) async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    let process = Process()
                    let output = Pipe()
                    process.executableURL = executable
                    process.arguments = arguments
                    process.environment = environment
                    process.standardInput = FileHandle.nullDevice
                    process.standardOutput = output
                    process.standardError = output
                    do {
                        try self.launch(process)
                        // Close the parent's writer so EOF follows child termination.
                        try? output.fileHandleForWriting.close()
                        var tail = ""
                        while true {
                            let data = output.fileHandleForReading.availableData
                            if data.isEmpty { break }
                            let text = String(decoding: data, as: UTF8.self)
                            tail = String((tail + text).suffix(12_000))
                            onOutput(text)
                        }
                        process.waitUntilExit()
                        try? output.fileHandleForReading.close()
                        let cancelled = self.finish()
                        if cancelled {
                            continuation.resume(throwing: CancellationError())
                        } else if process.terminationStatus != 0 {
                            continuation.resume(throwing: ClipError.processFailed(
                                tail.isEmpty ? "The command exited with code \(process.terminationStatus)." : tail
                            ))
                        } else {
                            continuation.resume()
                        }
                    } catch {
                        _ = self.finish()
                        try? output.fileHandleForReading.close()
                        try? output.fileHandleForWriting.close()
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            self.cancel()
        }
    }
}

struct Tools {
    let downloader: URL
    let ffmpeg: URL
    let deno: URL
    let environment: [String: String]

    static func discover() throws -> Tools {
        var environment = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.local/bin",
                     "\(home)/.deno/bin", "/usr/bin", "/bin"]
            + (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        environment["PATH"] = paths.joined(separator: ":")
        func locate(_ name: String) throws -> URL {
            // DMG builds use private bundled tools. Development builds can use Homebrew.
            if let directory = Bundle.main.resourceURL?.appendingPathComponent("Tools") {
                let tool = directory.appendingPathComponent(name)
                if FileManager.default.isExecutableFile(atPath: tool.path) { return tool }
            }
            for path in paths {
                let url = URL(fileURLWithPath: path).appendingPathComponent(name)
                if FileManager.default.isExecutableFile(atPath: url.path) { return url }
            }
            throw ClipError.missingTool(name)
        }
        _ = try locate("ffprobe")
        // DMG builds run the self-updating copy in Application Support once it exists.
        let downloader = try ManagedDownloader.current ?? locate("yt-dlp")
        return try Tools(downloader: downloader, ffmpeg: locate("ffmpeg"),
                         deno: locate("deno"), environment: environment)
    }
}
