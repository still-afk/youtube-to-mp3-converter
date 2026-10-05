#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -s)" == "Darwin" ]] || { echo "A Mac is required to create the DMG." >&2; exit 1; }
command -v gh >/dev/null || { echo "Install the build helper first: brew install gh ripgrep" >&2; exit 1; }
command -v rg >/dev/null || { echo "Install the build helper first: brew install ripgrep" >&2; exit 1; }
APP_NAME="YouTube to MP3 Converter"
bash scripts/build-app.sh --standalone
APP="$PWD/dist/$APP_NAME.app"
for TOOL in yt-dlp deno ffmpeg ffprobe; do
  test -x "$APP/Contents/Resources/Tools/$TOOL"
done
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cp -R "$APP" "$WORK/$APP_NAME.app"
ln -s /Applications "$WORK/Applications"
cp Resources/Install.txt "$WORK/Read me first.txt"
cp -R "$APP/Contents/Resources/ThirdParty" "$WORK/Third-party source and notices"
DMG="$PWD/dist/$APP_NAME-$(uname -m).dmg"
hdiutil create -volname "$APP_NAME" -srcfolder "$WORK" -ov -format UDZO "$DMG"
hdiutil verify "$DMG"
echo "Created: $DMG"
echo "This build is locally signed, not Apple notarized."
