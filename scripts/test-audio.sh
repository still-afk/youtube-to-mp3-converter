#!/bin/bash
set -euo pipefail
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
ffmpeg -hide_banner -loglevel error -nostdin -y \
  -f lavfi -i "color=c=black:s=320x180:r=24:d=6" \
  -f lavfi -i "sine=frequency=440:sample_rate=44100:duration=6" \
  -c:v libx264 -pix_fmt yuv420p -c:a aac -shortest "$WORK/input with spaces.mp4"
ffmpeg -hide_banner -loglevel error -nostdin -y \
  -ss 1.250000 -i "$WORK/input with spaces.mp4" -t 2.500000 \
  -map 0:a:0 -vn -c:a libmp3lame -b:a 192k \
  -map_metadata -1 -f mp3 "$WORK/output.mp3"
ffprobe -v error -show_entries stream=codec_name,codec_type:format=duration \
  -of json "$WORK/output.mp3" | python3 -c '
import json, sys
result = json.load(sys.stdin)
assert len(result["streams"]) == 1, result
assert result["streams"][0]["codec_name"] == "mp3", result
assert result["streams"][0]["codec_type"] == "audio", result
duration = float(result["format"]["duration"])
assert abs(duration - 2.5) < 0.1, duration
print(f"PASS: MP3 audio only; requested 2.500 seconds, container duration {duration:.6f} seconds.")
'
