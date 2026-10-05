import AppKit
import AVFoundation
import Combine
import ClipCore
import UniformTypeIdentifiers

@MainActor
final class ClipModel: ObservableObject {
    @Published var urlText = ""
    @Published var inText = "00:00.000"
    @Published var outText = "00:00.000"
    @Published var bitrate = 192
    @Published var title = "No video loaded"
    @Published var status = "Paste a YouTube link to begin."
    @Published var log = ""
    @Published var errorMessage: String?
    @Published var duration = 0.0
    @Published var playhead = 0.0
    @Published var busy = false
    @Published var toolMessage = ""
    @Published var toolsReady = false
    @Published var player: AVPlayer?
    @Published var lastExport: URL?

    private var previewURL: URL?
    private var workspace: URL?
    private var timeObserver: Any?
    private var previewEnd: Double?
    private var runner: ProcessRunner?
    private var task: Task<Void, Never>?

    init() { checkTools() }

    var range: ClipRange? {
        guard let start = try? ClipTime.parse(inText), let end = try? ClipTime.parse(outText) else { return nil }
        return try? ClipRange(start: start, end: end, videoDuration: duration)
    }

    var rangeMessage: String {
        guard previewURL != nil else { return "Load a video to select a clip." }
        do {
            let start = try ClipTime.parse(inText)
            let end = try ClipTime.parse(outText)
            let range = try ClipRange(start: start, end: end, videoDuration: duration)
            return "Clip length \(ClipTime.display(range.duration))"
        } catch { return error.localizedDescription }
    }

    func checkTools() {
        do {
            _ = try Tools.discover()
            toolsReady = true
            toolMessage = "Download and audio tools are ready."
        } catch {
            toolsReady = false
            toolMessage = error.localizedDescription
        }
    }

    func markIn() { inText = ClipTime.display(min(playhead, duration)) }
    func markOut() { outText = ClipTime.display(min(playhead, duration)) }

    func seek(_ seconds: Double) {
        previewEnd = nil
        player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600),
                     toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func previewClip() {
        guard let range, let player else { return }
        player.pause()
        previewEnd = range.end
        player.seek(to: CMTime(seconds: range.start, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] completed in
            Task { @MainActor in
                guard completed, let self, self.previewEnd != nil else { return }
                self.player?.play()
            }
        }
    }

    private func appendLog(_ text: String) {
        log = String((log + text).suffix(30_000))
    }

    func cancel() {
        guard busy else { return }
        status = "Cancelling…"
        runner?.cancel()
        task?.cancel()
    }

    func load() {
        guard !busy else { return }
        do {
            let url = try YouTubeURL.canonical(urlText)
            let tools = try Tools.discover()
            busy = true
            errorMessage = nil
            log = ""
            status = "Downloading a temporary video preview…"
            player?.pause()
            let worker = ProcessRunner()
            runner = worker
            task = Task {
                var pendingDirectory: URL?
                defer {
                    if let pendingDirectory { try? FileManager.default.removeItem(at: pendingDirectory) }
                    busy = false
                    runner = nil
                    task = nil
                }
                do {
                    let directory = FileManager.default.temporaryDirectory
                        .appendingPathComponent("ClipAudio-\(UUID().uuidString)", isDirectory: true)
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    pendingDirectory = directory
                    let video = directory.appendingPathComponent("preview.mp4")
                    let arguments = [
                        "--ignore-config", "--no-playlist", "--no-cache-dir", "--newline",
                        "--match-filters", "!is_live & !is_upcoming",
                        "--socket-timeout", "30", "--retries", "3",
                        "--js-runtimes", "deno:\(tools.deno.path)",
                        "--ffmpeg-location", tools.ffmpeg.deletingLastPathComponent().path,
                        "--write-info-json", "--no-write-playlist-metafiles",
                        "-f", "bestvideo[height<=720][ext=mp4][vcodec^=avc1]+bestaudio[ext=m4a]/best[height<=720][ext=mp4][vcodec^=avc1]",
                        "--merge-output-format", "mp4",
                        "-o", video.path, "--", url.absoluteString
                    ]
                    try await worker.run(executable: tools.downloader, arguments: arguments,
                                         environment: tools.environment) { [weak self] text in
                        Task { @MainActor in self?.appendLog(text) }
                    }
                    try Task.checkCancellation()
                    status = "Preparing the preview…"
                    let asset = AVURLAsset(url: video)
                    let playable = try await asset.load(.isPlayable)
                    let assetDuration = try await asset.load(.duration).seconds
                    let audio = try await asset.loadTracks(withMediaType: .audio)
                    guard playable, assetDuration.isFinite, assetDuration > 0, !audio.isEmpty else {
                        throw ClipError.processFailed("This video could not be previewed or has no audio track.")
                    }
                    try Task.checkCancellation()
                    let metadataURL = directory.appendingPathComponent("preview.info.json")
                    let metadata = (try? Data(contentsOf: metadataURL))
                        .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                    detachPlayer()
                    if let workspace { try? FileManager.default.removeItem(at: workspace) }
                    workspace = directory
                    pendingDirectory = nil
                    previewURL = video
                    duration = assetDuration
                    playhead = 0
                    inText = ClipTime.display(0)
                    // Floor the editable endpoint to avoid rounding beyond the actual duration.
                    outText = ClipTime.display(floor(assetDuration * 1000) / 1000)
                    title = metadata?["title"] as? String ?? "YouTube video"
                    urlText = url.absoluteString
                    let player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
                    self.player = player
                    timeObserver = player.addPeriodicTimeObserver(
                        forInterval: CMTime(seconds: 0.05, preferredTimescale: 600),
                        queue: .main
                    ) { [weak self] time in
                        Task { @MainActor in
                            guard let self, time.seconds.isFinite else { return }
                            self.playhead = max(0, min(time.seconds, self.duration))
                            if let end = self.previewEnd, time.seconds >= end {
                                self.player?.pause()
                                self.previewEnd = nil
                            }
                        }
                    }
                    status = "Ready. Scrub the video, then mark your in and out points."
                } catch is CancellationError {
                    status = "Download cancelled."
                } catch {
                    errorMessage = error.localizedDescription
                    status = "Could not load the video. Check the details below."
                }
            }
        } catch { errorMessage = error.localizedDescription }
    }

    func export() {
        guard !busy, let input = previewURL, let range else { return }
        do {
            let tools = try Tools.discover()
            let panel = NSSavePanel()
            panel.allowedContentTypes = [UTType.mp3]
            panel.canCreateDirectories = true
            panel.title = "Save audio clip"
            let cleanTitle = title.components(separatedBy: CharacterSet(charactersIn: "/:\\\n\r"))
                .joined(separator: " ")
            panel.nameFieldStringValue = String(cleanTitle.prefix(120)) + " clip.mp3"
            guard panel.runModal() == .OK, let destination = panel.url else { return }
            player?.pause()
            previewEnd = nil
            busy = true
            errorMessage = nil
            log = ""
            status = "Encoding the selected audio as MP3…"
            let worker = ProcessRunner()
            runner = worker
            let selectedBitrate = bitrate
            task = Task {
                // Encode beside the destination, then replace only after success.
                let staging = destination.deletingLastPathComponent()
                    .appendingPathComponent(".ClipAudio-\(UUID().uuidString).mp3")
                defer {
                    try? FileManager.default.removeItem(at: staging)
                    busy = false
                    runner = nil
                    task = nil
                }
                do {
                    try await worker.run(
                        executable: tools.ffmpeg,
                        arguments: ExportCommand.arguments(input: input, output: staging,
                                                           range: range, bitrate: selectedBitrate),
                        environment: tools.environment
                    ) { [weak self] text in
                        Task { @MainActor in self?.appendLog(text) }
                    }
                    try Task.checkCancellation()
                    if FileManager.default.fileExists(atPath: destination.path) {
                        _ = try FileManager.default.replaceItemAt(destination, withItemAt: staging)
                    } else {
                        try FileManager.default.moveItem(at: staging, to: destination)
                    }
                    lastExport = destination
                    status = "Saved \(destination.lastPathComponent)"
                } catch is CancellationError {
                    status = "Export cancelled. Your existing file was not changed."
                } catch {
                    errorMessage = error.localizedDescription
                    status = "Export failed. Your existing file was not changed."
                }
            }
        } catch { errorMessage = error.localizedDescription }
    }

    func revealExport() {
        guard let lastExport else { return }
        NSWorkspace.shared.activateFileViewerSelecting([lastExport])
    }

    private func detachPlayer() {
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        timeObserver = nil
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        previewEnd = nil
    }

    func shutdown() {
        runner?.cancel()
        task?.cancel()
        detachPlayer()
        if let workspace { try? FileManager.default.removeItem(at: workspace) }
    }
}
