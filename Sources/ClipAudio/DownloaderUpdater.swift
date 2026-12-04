import CryptoKit
import Darwin
import Foundation
import ClipCore

struct DownloaderUpdate: Sendable {
    let before: String?
    let after: String?
    var changed: Bool { before != nil && after != nil && before != after }
}

/// A signed app cannot rewrite files inside its own bundle, so DMG builds copy
/// yt-dlp to Application Support and let it update itself there. The bundled
/// copy stays as the fallback. Development builds keep using Homebrew.
enum ManagedDownloader {
    static var bundled: URL? {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("Tools/yt-dlp"),
              FileManager.default.isExecutableFile(atPath: url.path) else { return nil }
        return url
    }

    static var directory: URL {
        // CI points this at a temporary folder so tests never touch a real profile.
        if let path = ProcessInfo.processInfo.environment["CLIPAUDIO_SUPPORT_DIR"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("YouTube to MP3 Converter/Tools", isDirectory: true)
    }

    static var executable: URL { directory.appendingPathComponent("yt-dlp") }

    /// Nil means there is no bundled copy, so the caller should look in Homebrew.
    static var current: URL? {
        guard let bundled else { return nil }
        return FileManager.default.isExecutableFile(atPath: executable.path) ? executable : bundled
    }
}

final class OutputBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var value = ""
    func append(_ text: String) { lock.lock(); value += text; lock.unlock() }
    var text: String { lock.lock(); defer { lock.unlock() }; return value }
}

enum DownloaderUpdater {
    private static let lastCheckKey = "LastDownloaderUpdateCheck"

    /// Makes sure the managed copy exists and is at least as new as the bundled one,
    /// then runs `yt-dlp -U` if forced or if a day has passed since the last check.
    /// yt-dlp's updater verifies the download against the release's SHA2-256SUMS file.
    static func refresh(force: Bool, environment: [String: String],
                        onOutput: @escaping @Sendable (String) -> Void = { _ in }) async -> DownloaderUpdate? {
        guard let bundled = ManagedDownloader.bundled else { return nil }
        let managed = ManagedDownloader.executable
        let bundledVersion = await version(of: bundled, environment: environment)
        var current = await version(of: managed, environment: environment)

        // First launch, a damaged copy, or a new app release with a newer bundled yt-dlp.
        if current == nil || isNewer(bundledVersion, than: current) {
            do {
                try install(bundled, at: managed)
                current = await version(of: managed, environment: environment)
            } catch {
                onOutput("Could not copy yt-dlp to \(managed.path): \(error.localizedDescription)\n")
                return DownloaderUpdate(before: bundledVersion, after: bundledVersion)
            }
        }

        let lastCheck = UserDefaults.standard.object(forKey: lastCheckKey) as? Date
        guard force || DownloaderUpdatePolicy.isDue(lastCheck: lastCheck, now: Date()) else {
            return DownloaderUpdate(before: current, after: current)
        }

        let output = OutputBuffer()
        var succeeded = true
        do {
            try await ProcessRunner().run(executable: managed,
                                          arguments: ["--ignore-config", "--no-cache-dir", "-U"],
                                          environment: environment) { text in
                output.append(text)
                onOutput(text)
            }
        } catch {
            succeeded = false
            onOutput("yt-dlp update failed: \(error.localizedDescription)\n")
        }
        // yt-dlp reports some update failures with exit code 0, so check its output too.
        if output.text.contains("ERROR:") { succeeded = false }
        clearQuarantine(managed)

        // yt-dlp asks api.github.com, which allows 60 anonymous requests an hour per IP.
        // Shared networks can hit that, so fall back to the release download links.
        if !succeeded {
            do {
                let installed = await version(of: managed, environment: environment)
                if try await installLatestRelease(at: managed, current: installed, onOutput: onOutput) != nil {
                    succeeded = true
                }
            } catch {
                onOutput("Direct yt-dlp download failed: \(error.localizedDescription)\n")
            }
        }

        var after = await version(of: managed, environment: environment)
        if after == nil {
            // The new file does not run. Put the bundled copy back.
            onOutput("The updated yt-dlp did not start. Restoring the bundled copy.\n")
            try? install(bundled, at: managed)
            after = await version(of: managed, environment: environment)
            succeeded = false
        }
        if succeeded { UserDefaults.standard.set(Date(), forKey: lastCheckKey) }
        return DownloaderUpdate(before: current, after: after)
    }

    /// Returns the installed tag, or "current" if the installed copy is already the latest.
    private static func installLatestRelease(at destination: URL, current: String?,
                                             onOutput: @escaping @Sendable (String) -> Void) async throws -> String? {
        let base = "https://github.com/yt-dlp/yt-dlp/releases"
        // github.com/.../releases/latest redirects to .../releases/tag/<version>.
        var request = URLRequest(url: URL(string: "\(base)/latest")!)
        request.httpMethod = "HEAD"
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let tag = response.url?.lastPathComponent, DownloaderVersion.parse(tag) == tag else {
            throw ClipError.processFailed("Could not read the latest yt-dlp version from GitHub.")
        }
        if let current, !DownloaderVersion.isNewer(tag, than: current) {
            onOutput("yt-dlp \(current) is the latest release.\n")
            return "current"
        }
        onOutput("Downloading yt-dlp \(tag) from \(base)/tag/\(tag)\n")
        let sums = try await fetch(URL(string: "\(base)/download/\(tag)/SHA2-256SUMS")!)
        let expected = String(decoding: sums, as: UTF8.self)
            .split(whereSeparator: \.isNewline)
            .map { $0.split(separator: " ", omittingEmptySubsequences: true) }
            .first { $0.count == 2 && $0[1] == "yt-dlp_macos" }
            .map { String($0[0]).lowercased() }
        guard let expected else {
            throw ClipError.processFailed("The yt-dlp \(tag) release has no checksum for yt-dlp_macos.")
        }
        let binary = try await fetch(URL(string: "\(base)/download/\(tag)/yt-dlp_macos")!)
        let actual = SHA256.hash(data: binary).map { String(format: "%02x", $0) }.joined()
        guard actual == expected else {
            throw ClipError.processFailed("The downloaded yt-dlp \(tag) did not match its published checksum.")
        }
        let folder = destination.deletingLastPathComponent()
        let download = folder.appendingPathComponent(".yt-dlp-download-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: download) }
        try binary.write(to: download, options: .atomic)
        try install(download, at: destination)
        onOutput("Updated yt-dlp to \(tag). Checksum verified.\n")
        return tag
    }

    private static func fetch(_ url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let status = (response as? HTTPURLResponse)?.statusCode, status == 200 else {
            throw ClipError.processFailed("GitHub returned an error for \(url.absoluteString).")
        }
        return data
    }

    static func version(of url: URL, environment: [String: String]) async -> String? {
        guard FileManager.default.isExecutableFile(atPath: url.path) else { return nil }
        let output = OutputBuffer()
        do {
            try await ProcessRunner().run(executable: url, arguments: ["--ignore-config", "--version"],
                                          environment: environment) { output.append($0) }
        } catch { return nil }
        return DownloaderVersion.parse(output.text)
    }

    private static func isNewer(_ candidate: String?, than current: String?) -> Bool {
        guard let candidate, let current else { return false }
        return DownloaderVersion.isNewer(candidate, than: current)
    }

    /// Copies beside the destination, then renames, so a running yt-dlp keeps its file.
    private static func install(_ source: URL, at destination: URL) throws {
        let manager = FileManager.default
        let folder = destination.deletingLastPathComponent()
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let staging = folder.appendingPathComponent(".yt-dlp-\(UUID().uuidString)")
        defer { try? manager.removeItem(at: staging) }
        try manager.copyItem(at: source, to: staging)
        try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: staging.path)
        clearQuarantine(staging)
        guard Darwin.rename(staging.path, destination.path) == 0 else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: destination.path])
        }
    }

    /// A browser-downloaded DMG marks its files as quarantined, and copies keep the mark.
    /// macOS can then refuse to run the copied tool outside the approved app.
    private static func clearQuarantine(_ url: URL) {
        _ = removexattr(url.path, "com.apple.quarantine", 0)
    }
}

/// `ClipAudio --update-downloader` runs one forced update without opening a window.
/// The CI self-update test uses it.
enum HeadlessUpdate {
    static func run() -> Never {
        let done = DispatchSemaphore(value: 0)
        let environment = ProcessInfo.processInfo.environment
        Task.detached {
            let result = await DownloaderUpdater.refresh(force: true, environment: environment) { text in
                FileHandle.standardOutput.write(Data(text.utf8))
            }
            print("RESULT before=\(result?.before ?? "none") after=\(result?.after ?? "none")")
            done.signal()
        }
        done.wait()
        exit(0)
    }
}
