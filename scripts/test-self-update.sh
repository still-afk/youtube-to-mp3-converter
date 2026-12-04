#!/bin/bash
# Checks that the app's updater turns an old bundled yt-dlp into the latest release.
set -euo pipefail
cd "$(dirname "$0")/.."
OLD_VERSION="${OLD_VERSION:-2026.08.19}"
APP_NAME="YouTube to MP3 Converter"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
LATEST="$(gh api repos/yt-dlp/yt-dlp/releases/latest --jq .tag_name)"

# Work on a copy so the packaged app stays untouched.
cp -R "dist/$APP_NAME.app" "$WORK/$APP_NAME.app"
BIN="$WORK/$APP_NAME.app/Contents/MacOS/ClipAudio"
BUNDLED="$WORK/$APP_NAME.app/Contents/Resources/Tools/yt-dlp"
curl --fail --location --retry 3 \
  "https://github.com/yt-dlp/yt-dlp/releases/download/$OLD_VERSION/yt-dlp_macos" -o "$BUNDLED"
chmod +x "$BUNDLED"
codesign --force --sign - "$BUNDLED"
# Mimic a browser download so the quarantine cleanup is exercised.
xattr -w com.apple.quarantine "0081;00000000;Safari;" "$BUNDLED"
test "$("$BUNDLED" --version)" = "$OLD_VERSION"

export CLIPAUDIO_SUPPORT_DIR="$WORK/support"
OUTPUT="$("$BIN" --update-downloader)"
echo "$OUTPUT"
echo "$OUTPUT" | grep -F "RESULT before=$OLD_VERSION after=$LATEST"
MANAGED="$CLIPAUDIO_SUPPORT_DIR/yt-dlp"
test "$("$MANAGED" --version)" = "$LATEST"
if xattr -p com.apple.quarantine "$MANAGED" 2>/dev/null; then
  echo "The managed copy is still quarantined." >&2
  exit 1
fi
echo "PASS: updated yt-dlp from $OLD_VERSION to $LATEST and it runs."

# A second run should find nothing to update and keep the same file.
OUTPUT="$("$BIN" --update-downloader)"
echo "$OUTPUT" | grep -F "RESULT before=$LATEST after=$LATEST"
echo "PASS: second check left the current release in place."
