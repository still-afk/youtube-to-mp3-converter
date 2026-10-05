#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Build this app on macOS with Xcode command line tools installed." >&2
  exit 1
fi
swift test
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"
APP="$PWD/dist/YouTube to MP3 Converter.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/ClipAudio" "$APP/Contents/MacOS/ClipAudio"
cp Resources/Info.plist "$APP/Contents/Info.plist"
bash scripts/make-icon.sh
cp .packaging/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
if [[ "${1:-}" == "--standalone" ]]; then
  bash scripts/prepare-tools.sh
  mkdir -p "$APP/Contents/Resources/Tools" "$APP/Contents/Resources/ThirdParty"
  cp vendor/tools/* "$APP/Contents/Resources/Tools/"
  cp -R vendor/notices/. "$APP/Contents/Resources/ThirdParty/"
  for TOOL in "$APP/Contents/Resources/Tools/"*; do
    codesign --force --sign - "$TOOL"
  done
fi
codesign --force --sign - "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
echo "Built $APP"
echo "Open it with: open \"$APP\""
