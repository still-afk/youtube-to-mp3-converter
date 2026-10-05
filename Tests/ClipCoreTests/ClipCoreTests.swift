import XCTest
@testable import ClipCore

final class ClipCoreTests: XCTestCase {
    func testTimeFormats() throws {
        XCTAssertEqual(try ClipTime.parse("90.5"), 90.5)
        XCTAssertEqual(try ClipTime.parse("01:30.500"), 90.5)
        XCTAssertEqual(try ClipTime.parse("1:02:03.25"), 3723.25)
        XCTAssertEqual(try ClipTime.parse(" 0:05 "), 5)
        XCTAssertEqual(ClipTime.display(90.5), "01:30.500")
        XCTAssertEqual(ClipTime.display(3599.9999), "01:00:00.000")
    }

    func testInvalidTimes() {
        for text in ["", "-1", "NaN", "inf", "1:60", "1::2", "1:2:3:4", "0.5:10", "1:2.5:3", "1e3"] {
            XCTAssertThrowsError(try ClipTime.parse(text), text)
        }
    }

    func testURLs() throws {
        let expected = "https://www.youtube.com/watch?v=abcdefghijk"
        for text in [
            "https://youtu.be/abcdefghijk?t=20",
            "https://www.youtube.com/watch?v=abcdefghijk&list=ignored",
            "https://m.youtube.com/shorts/abcdefghijk",
            "https://youtube.com/embed/abcdefghijk"
        ] {
            XCTAssertEqual(try YouTubeURL.canonical(text).absoluteString, expected)
        }
    }

    func testRejectsOtherHostsAndMalformedURLs() {
        for text in [
            "https://youtube.com.evil.example/watch?v=abcdefghijk",
            "file:///etc/passwd", "--exec rm",
            "https://youtube.com/playlist?list=abcdefghijk",
            "https://youtube.com/watch?v=short",
            "https://user:pass@youtube.com/watch?v=abcdefghijk",
            "https://youtube.com:444/watch?v=abcdefghijk",
            "https://youtu.be/abcdefghijk/extra"
        ] {
            XCTAssertThrowsError(try YouTubeURL.canonical(text), text)
        }
    }

    func testRanges() throws {
        XCTAssertEqual(try ClipRange(start: 10, end: 20, videoDuration: 20).duration, 10)
        XCTAssertThrowsError(try ClipRange(start: 20, end: 10, videoDuration: 30))
        XCTAssertThrowsError(try ClipRange(start: -1, end: 10, videoDuration: 30))
        XCTAssertThrowsError(try ClipRange(start: 0, end: 31, videoDuration: 30))
        XCTAssertThrowsError(try ClipRange(start: 10, end: 10, videoDuration: 30))
        XCTAssertThrowsError(try ClipRange(start: 0, end: .infinity, videoDuration: 30))
    }

    func testExportArguments() throws {
        let input = URL(fileURLWithPath: "/tmp/input with spaces.mp4")
        let output = URL(fileURLWithPath: "/tmp/output.mp3")
        let range = try ClipRange(start: 1.25, end: 3.75, videoDuration: 10)
        let args = ExportCommand.arguments(input: input, output: output, range: range, bitrate: 192)
        XCTAssertEqual(args[args.firstIndex(of: "-ss")! + 1], "1.250000")
        XCTAssertEqual(args[args.firstIndex(of: "-t")! + 1], "2.500000")
        XCTAssertEqual(args[args.firstIndex(of: "-i")! + 1], input.path)
        XCTAssertTrue(args.contains("libmp3lame"))
        XCTAssertTrue(args.contains("192k"))
        XCTAssertEqual(args.last, output.path)
    }
}
