#!/bin/bash
# Run only on a Mac. Source archives are included with packaged builds.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -s)" == "Darwin" ]] || { echo "A Mac is required." >&2; exit 1; }
export MACOSX_DEPLOYMENT_TARGET=13.0
ARCH="$(uname -m)"
case "$ARCH" in
  arm64) DENO_TARGET=aarch64-apple-darwin ;;
  x86_64) DENO_TARGET=x86_64-apple-darwin ;;
  *) echo "Unsupported architecture: $ARCH" >&2; exit 1 ;;
esac
mkdir -p vendor/tools vendor/notices vendor/build
ROOT="$PWD/vendor"
if [[ -f "$ROOT/tools/.complete-$ARCH" ]]; then
  echo "Bundled tools already prepared for $ARCH."
  exit 0
fi
JOBS="$(sysctl -n hw.ncpu)"
# Use official release metadata. Store exact versions and URLs beside the tools.
YT_TAG="$(gh api repos/yt-dlp/yt-dlp/releases/latest --jq .tag_name)"
DENO_TAG="$(gh api repos/denoland/deno/releases/latest --jq .tag_name)"
FFMPEG_VERSION=8.0
LAME_VERSION=3.100
YT_URL="https://github.com/yt-dlp/yt-dlp/releases/download/$YT_TAG/yt-dlp_macos"
DENO_URL="https://github.com/denoland/deno/releases/download/$DENO_TAG/deno-$DENO_TARGET.zip"
FFMPEG_URL="https://ffmpeg.org/releases/ffmpeg-$FFMPEG_VERSION.tar.xz"
LAME_URL="https://downloads.sourceforge.net/project/lame/lame/$LAME_VERSION/lame-$LAME_VERSION.tar.gz"
curl --fail --location --retry 3 "$YT_URL" -o "$ROOT/tools/yt-dlp"
curl --fail --location --retry 3 "$DENO_URL" -o "$ROOT/build/deno.zip"
unzip -o "$ROOT/build/deno.zip" -d "$ROOT/tools"
chmod +x "$ROOT/tools/yt-dlp" "$ROOT/tools/deno"
curl --fail --location --retry 3 "$FFMPEG_URL" -o "$ROOT/notices/ffmpeg-source.tar.xz"
curl --fail --location --retry 3 "$LAME_URL" -o "$ROOT/notices/lame-source.tar.gz"
curl --fail --location --retry 3 \
  "https://github.com/yt-dlp/yt-dlp/archive/refs/tags/$YT_TAG.tar.gz" \
  -o "$ROOT/notices/yt-dlp-source.tar.gz"
curl --fail --location --retry 3 \
  "https://github.com/denoland/deno/archive/refs/tags/$DENO_TAG.tar.gz" \
  -o "$ROOT/notices/deno-source.tar.gz"
cp Resources/ThirdParty.md "$ROOT/notices/README.md"
printf 'Architecture: %s\n' "$ARCH" > "$ROOT/notices/versions.txt"
printf '%s\n' "$YT_URL" "$DENO_URL" "$FFMPEG_URL" "$LAME_URL" >> "$ROOT/notices/versions.txt"
cp scripts/prepare-tools.sh "$ROOT/notices/build-tools.sh"

cd "$ROOT/build"
tar -xzf "$ROOT/notices/lame-source.tar.gz"
cd "lame-$LAME_VERSION"
./configure --prefix="$ROOT/build/prefix" --disable-shared --enable-static \
  --disable-frontend --disable-decoder CFLAGS="-O2 -mmacosx-version-min=13.0"
make -j "$JOBS"
make install
cd "$ROOT/build"
tar -xf "$ROOT/notices/ffmpeg-source.tar.xz"
cd "ffmpeg-$FFMPEG_VERSION"
# No Homebrew-linked libraries. The encoder is statically linked with LAME.
# Restrict formats to what this app needs; preview decoding is handled by AVKit.
./configure \
  --prefix="$ROOT/build/prefix" \
  --disable-everything --disable-autodetect --disable-network \
  --disable-shared --enable-static --disable-doc --disable-ffplay --disable-x86asm \
  --enable-ffmpeg --enable-ffprobe \
  --enable-avcodec --enable-avformat --enable-avfilter --enable-swresample \
  --enable-libmp3lame --enable-encoder=libmp3lame \
  --enable-decoder=aac,mp3,mp3float,pcm_s16le \
  --enable-parser=aac,h264,mpegaudio \
  --enable-demuxer=mov,mp3,concat \
  --enable-muxer=mov,mp4,mp3,ipod \
  --enable-protocol=file,pipe \
  --enable-filter=aresample,anull,aformat,atrim \
  --extra-cflags="-I$ROOT/build/prefix/include -mmacosx-version-min=13.0" \
  --extra-ldflags="-L$ROOT/build/prefix/lib -mmacosx-version-min=13.0"
make -j "$JOBS"
cp ffmpeg ffprobe "$ROOT/tools/"
cp COPYING.LGPLv2.1 LICENSE.md "$ROOT/notices/"
cp config.h ffbuild/config.log ffbuild/config.mak "$ROOT/notices/"
cd "$ROOT"
for TOOL in tools/ffmpeg tools/ffprobe tools/deno; do
  # Only system libraries are acceptable in a shareable package.
  if otool -L "$TOOL" | tail -n +2 | awk '{print $1}' \
    | rg -v '^(/usr/lib/|/System/Library/)' ; then
    echo "Non-system dependency found in $TOOL. Refusing to package." >&2
    exit 1
  fi
done
tools/yt-dlp --version
tools/deno --version
tools/ffmpeg -version
tools/ffprobe -version
shasum -a 256 tools/* notices/* > notices/SHA256SUMS.txt
touch "tools/.complete-$ARCH"
