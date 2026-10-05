import Foundation

public enum ClipError: LocalizedError {
    case invalidURL, invalidTime, invalidRange, missingTool(String), processFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL: return "Paste a YouTube video URL, not a playlist or channel URL."
        case .invalidTime: return "Use seconds, MM:SS, or HH:MM:SS. Decimals are allowed for seconds."
        case .invalidRange: return "The out point must be after the in point and within the video."
        case .missingTool(let name): return "Install \(name), then click Check tools. See the setup instructions."
        case .processFailed(let message): return message
        }
    }
}

public enum ClipTime {
    public static func parse(_ text: String) throws -> Double {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ":", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { throw ClipError.invalidTime }
        var result = 0.0
        for (index, part) in parts.enumerated() {
            guard !part.isEmpty, part.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
                  let value = Double(part), value.isFinite, value >= 0,
                  index == parts.count - 1 || value.rounded(.down) == value,
                  parts.count == 1 || index == 0 || value < 60 else {
                throw ClipError.invalidTime
            }
            result = result * 60 + value
        }
        guard result.isFinite else { throw ClipError.invalidTime }
        return result
    }

    public static func display(_ value: Double) -> String {
        guard value.isFinite, value >= 0, value < 1_000_000_000 else { return "00:00.000" }
        let milliseconds = Int((value * 1000).rounded())
        let hours = milliseconds / 3_600_000
        let minutes = milliseconds / 60_000 % 60
        let seconds = milliseconds / 1000 % 60
        let fraction = milliseconds % 1000
        if hours > 0 {
            return String(format: "%02d:%02d:%02d.%03d", hours, minutes, seconds, fraction)
        }
        return String(format: "%02d:%02d.%03d", minutes, seconds, fraction)
    }

    public static func argument(_ value: Double) -> String {
        String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}

public struct ClipRange: Equatable {
    public let start: Double
    public let end: Double
    public var duration: Double { end - start }

    public init(start: Double, end: Double, videoDuration: Double) throws {
        guard start.isFinite, end.isFinite, videoDuration.isFinite,
              start >= 0, end > start, end <= videoDuration else { throw ClipError.invalidRange }
        self.start = start
        self.end = end
    }
}

public enum YouTubeURL {
    public static func canonical(_ text: String) throws -> URL {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: text),
              components.scheme == "https" || components.scheme == "http",
              components.user == nil, components.password == nil,
              components.port == nil,
              let host = components.host?.lowercased() else { throw ClipError.invalidURL }
        let path = components.path.split(separator: "/").map(String.init)
        let identifier: String?
        if host == "youtu.be" && path.count == 1 {
            identifier = path[0]
        } else if ["youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com"].contains(host) {
            if path == ["watch"] {
                identifier = components.queryItems?.first(where: { $0.name == "v" })?.value
            } else if path.count == 2 && ["shorts", "embed", "live"].contains(path[0]) {
                identifier = path[1]
            } else {
                identifier = nil
            }
        } else {
            identifier = nil
        }
        guard let identifier, identifier.count == 11,
              identifier.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }),
              let url = URL(string: "https://www.youtube.com/watch?v=\(identifier)") else {
            throw ClipError.invalidURL
        }
        return url
    }
}

public enum ExportCommand {
    public static func arguments(input: URL, output: URL, range: ClipRange, bitrate: Int) -> [String] {
        [
            "-hide_banner", "-nostdin", "-y",
            "-ss", ClipTime.argument(range.start),
            "-i", input.path,
            "-t", ClipTime.argument(range.duration),
            "-map", "0:a:0", "-vn", "-c:a", "libmp3lame", "-b:a", "\(bitrate)k",
            "-map_metadata", "-1", "-f", "mp3", output.path
        ]
    }
}
