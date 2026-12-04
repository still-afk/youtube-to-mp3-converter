import SwiftUI
import AppKit
import AVKit
import ClipCore

@main
@MainActor
struct ClipAudioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = ClipModel()

    init() {
        if CommandLine.arguments.contains("--update-downloader") { HeadlessUpdate.run() }
    }

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .frame(minWidth: 760, minHeight: 720)
                .onAppear { delegate.model = model }
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 860, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: ClipModel?
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { model?.shutdown() }
}

@MainActor
struct VideoPreview: NSViewRepresentable {
    let player: AVPlayer?
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.showsFullScreenToggleButton = false
        view.videoGravity = .resizeAspect
        view.player = player
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}

@MainActor
struct ContentView: View {
    @ObservedObject var model: ClipModel
    @State private var showLog = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    Text("YouTube to MP3 Converter").font(.title.weight(.semibold))
                    Spacer()
                }
                Text("Load a video, select the part you want, and save its audio.")
                    .foregroundStyle(.secondary)

                HStack {
                    TextField("https://www.youtube.com/watch?v=…", text: $model.urlText)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { model.load() }
                        .disabled(model.busy)
                        .accessibilityLabel("YouTube video URL")
                    Button("Load video") { model.load() }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.busy || !model.toolsReady || model.urlText.isEmpty)
                }

                HStack {
                    Text(model.toolMessage).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if model.updatingDownloader { ProgressView().controlSize(.small) }
                    Button("Check tools") { model.checkToolsAndUpdate() }
                        .disabled(model.busy || model.updatingDownloader)
                }
                if !model.toolsReady {
                    Text("In Terminal, run: brew install yt-dlp ffmpeg deno")
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(Color.black)
                    if model.player != nil {
                        VideoPreview(player: model.player)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    } else {
                        VStack(spacing: 12) {
                            Image(systemName: "play.rectangle").font(.system(size: 44))
                            Text("Your video preview will appear here")
                            Text("The preview downloads first, at up to 720p.")
                                .font(.caption).foregroundStyle(.gray)
                        }
                        .foregroundStyle(.white)
                    }
                }
                .frame(height: 330)
                .accessibilityLabel("Video preview")

                Text(model.title).font(.headline).lineLimit(2)
                HStack {
                    Text(ClipTime.display(model.playhead))
                        .font(.system(.caption, design: .monospaced))
                        .frame(width: 100, alignment: .leading)
                    Slider(value: Binding(
                        get: { model.playhead },
                        set: { model.playhead = $0; model.seek($0) }
                    ), in: 0...max(model.duration, 0.001))
                    .disabled(model.player == nil || model.busy)
                    .accessibilityLabel("Video position")
                    Text(ClipTime.display(model.duration))
                        .font(.system(.caption, design: .monospaced))
                        .frame(width: 100, alignment: .trailing)
                }
                HStack(spacing: 20) {
                    pointField("In point", text: $model.inText, action: model.markIn)
                    pointField("Out point", text: $model.outText, action: model.markOut)
                    Button("Preview clip") { model.previewClip() }
                        .disabled(model.busy || model.range == nil)
                }
                .disabled(model.player == nil || model.busy)

                HStack {
                    Text(model.rangeMessage).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text("Seconds, MM:SS, or HH:MM:SS").font(.caption).foregroundStyle(.secondary)
                }
                Divider()
                HStack {
                    Picker("MP3 bitrate", selection: $model.bitrate) {
                        Text("128 kbps").tag(128)
                        Text("192 kbps").tag(192)
                        Text("256 kbps").tag(256)
                        Text("320 kbps").tag(320)
                    }
                    .frame(width: 210)
                    .disabled(model.busy)
                    Spacer()
                    if model.lastExport != nil {
                        Button("Show in Finder") { model.revealExport() }
                    }
                    Button("Save MP3…") { model.export() }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.busy || model.range == nil || !model.toolsReady)
                }
                HStack {
                    if model.busy { ProgressView().controlSize(.small) }
                    Text(model.status).font(.callout).textSelection(.enabled)
                    Spacer()
                    if model.busy { Button("Cancel") { model.cancel() } }
                }
                if let error = model.errorMessage {
                    Text(error).font(.callout).foregroundStyle(.red)
                        .textSelection(.enabled)
                }
                DisclosureGroup("Command details", isExpanded: $showLog) {
                    ScrollView {
                        Text(model.log.isEmpty ? "No commands have run yet." : model.log)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                    }
                    .frame(height: 150)
                    .background(Color.secondary.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                Text("Download only audio you own or have permission to save. Private, restricted, and live videos are not supported.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(24)
        }
    }

    private func pointField(_ label: String, text: Binding<String>, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            HStack {
                TextField("00:00.000", text: text)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .frame(width: 125)
                    .accessibilityLabel(label)
                Button("Mark") { action() }
                    .accessibilityLabel("Mark \(label.lowercased()) at current position")
            }
        }
    }
}
