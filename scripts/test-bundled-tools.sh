#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TOOLS="$PWD/dist/YouTube to MP3 Converter.app/Contents/Resources/Tools"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
# Homebrew's full FFmpeg only creates a test fixture. The app uses its bundled build.
ffmpeg -hide_banner -loglevel error -nostdin -y \
  -f lavfi -i "color=c=black:s=320x180:r=24:d=6" \
  -f lavfi -i "sine=frequency=440:sample_rate=44100:duration=6" \
  -c:v libx264 -pix_fmt yuv420p -c:a aac -shortest "$WORK/input.mp4"
"$TOOLS/ffmpeg" -hide_banner -loglevel error -nostdin -y \
  -ss 1.250000 -i "$WORK/input.mp4" -t 2.500000 \
  -map 0:a:0 -vn -c:a libmp3lame -b:a 192k \
  -map_metadata -1 -f mp3 "$WORK/output.mp3"
"$TOOLS/ffprobe" -v error -show_entries stream=codec_name,codec_type:format=duration \
  -of json "$WORK/output.mp3" | python3 -c '
import json, sys
result = json.load(sys.stdin)
assert len(result["streams"]) == 1, result
assert result["streams"][0]["codec_name"] == "mp3", result
assert abs(float(result["format"]["duration"]) - 2.5) < 0.1, result
print("PASS: bundled tools exported the selected audio.")
'
# Verify the stream-copy operation that yt-dlp uses when combining tracks.
"$TOOLS/ffmpeg" -hide_banner -loglevel error -nostdin -y \
  -i "$WORK/input.mp4" -map 0:v:0 -c copy -an "$WORK/video.mp4"
"$TOOLS/ffmpeg" -hide_banner -loglevel error -nostdin -y \
  -i "$WORK/input.mp4" -map 0:a:0 -c copy -vn "$WORK/audio.m4a"
"$TOOLS/ffmpeg" -hide_banner -loglevel error -nostdin -y \
  -i "$WORK/video.mp4" -i "$WORK/audio.m4a" \
  -map 0:v:0 -map 1:a:0 -c copy -movflags +faststart "$WORK/merged.mp4"
test -s "$WORK/merged.mp4"
"$TOOLS/yt-dlp" --version
"$TOOLS/deno" eval 'console.log("PASS: bundled JavaScript runtime")'
echo "PASS: bundled video merging and tool launch."
