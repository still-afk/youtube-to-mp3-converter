# YouTube to MP3 Converter

A native macOS app that turns a selected part of a YouTube video into an MP3. Paste a link, load the video preview, mark the in and out points, then choose where to save the file.

<img src="Resources/AppIcon.png" width="112" alt="App icon with an audio waveform and download arrow">

## Install the Apple Silicon app

No Terminal commands, Homebrew, Python, or developer tools are needed to install or use the release.

1. Open [release 0.3.0](https://github.com/still-afk/youtube-to-mp3-converter/releases/tag/v0.3.0).
2. Download the DMG asset ending in `arm64.dmg`.
3. Open the DMG and drag YouTube to MP3 Converter into Applications.
4. Open the app from Applications.

The repository is private. Downloads require a GitHub account with repository access, or you can share the downloaded DMG file directly.

This is a locally signed build, not Apple notarized. If macOS blocks it because the developer cannot be verified, review the warning and follow [Apple's Open Anyway instructions](https://support.apple.com/en-gb/102445) through System Settings > Privacy & Security. Do not override a damaged-app or malware warning. [Apple's security guidance](https://support.apple.com/en-gb/102445)

The final Apple Silicon build passed six core tests, MP3 clip export, video-track merging, bundled tool launch, app launch, bundled icon presence, and disk-image integrity checks. See the [successful build run](https://github.com/still-afk/youtube-to-mp3-converter/actions/runs/37376973769). Interactive playback and the full YouTube-to-save-dialog flow still need a user test.

The sections below are for developers who want to build or change the app.

## Shareable DMG

The project now has a self-contained DMG packaging path. It includes yt-dlp, Deno, FFmpeg, and ffprobe inside the app, plus an Applications shortcut on the disk image. The recipient does not need Homebrew or Terminal.

Building the Swift app and creating the disk image requires a Mac. The project uses a GitHub-hosted Apple Silicon Mac runner for packaging. The primary development environment is Linux.

To build the DMG on your Mac, install Xcode command line tools and the build helpers:

```sh
xcode-select --install
brew install gh ripgrep
```

GitHub CLI access is used to resolve the current yt-dlp and Deno releases. If you are running the script locally, configure your own GitHub CLI login first. The workflow uses its built-in GitHub token instead.

Then run from the project folder:

```sh
bash scripts/package-dmg.sh
```

This builds FFmpeg and LAME from source, bundles the tools, runs the Swift tests, signs the app locally, and writes `dist/YouTube to MP3 Converter-arm64.dmg` or `dist/YouTube to MP3 Converter-x86_64.dmg`. Source archives, versions, and build settings are included for the bundled tools. The standalone preparation script needs internet access.

An alternative is the included GitHub Actions workflow, `.github/workflows/build-mac-dmg.yml`. It has a manual trigger and builds an Apple Silicon DMG, then uploads a private build artifact. The separate `publish-release.yml` workflow verifies that the build succeeded and uploads the installer to a private release. GitHub documents the runner architecture in its [hosted runner reference](https://docs.github.com/en/actions/reference/runners/github-hosted-runners).

The default package is ad hoc signed, not Apple notarized. A DMG alone does not provide an Apple notarization ticket. For a release that avoids unverified-developer warnings, use Developer ID signing and notarize the app and disk image. See [Apple's distribution guidance](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).

The source declares macOS 13 as its minimum. Current bundled yt-dlp and Deno releases may set a newer minimum. Verify the built package on the recipient's macOS version before sending it.

## Requirements

- macOS 13 or later.
- Xcode command line tools for building.
- Homebrew with yt-dlp, FFmpeg, and Deno installed.

yt-dlp downloads the preview. Its documentation recommends FFmpeg, yt-dlp-ejs, and a JavaScript runtime for full YouTube support, with Deno recommended. Use a current yt-dlp installation that includes yt-dlp-ejs. [yt-dlp documentation](https://github.com/yt-dlp/yt-dlp)

## Build and open

Install Homebrew first if it is not already on your Mac. Then run these commands in Terminal:

```sh
xcode-select --install
brew install yt-dlp ffmpeg deno
```

Skip `xcode-select --install` if you already have the tools. Extract this project, open Terminal in the `ClipAudio` folder, then run:

```sh
bash scripts/build-app.sh
open "dist/YouTube to MP3 Converter.app"
```

The development build script runs the unit tests, builds the executable, creates `dist/YouTube to MP3 Converter.app`, and applies a local ad hoc signature. You can move the resulting app to Applications. In this development build the downloader and encoding tools remain external dependencies. Use `package-dmg.sh` for a bundled, shareable build.

The source package is not itself a prebuilt or notarized app. The macOS interface compiles on the GitHub runner and the six Swift tests pass. Installer checks also test the bundled tools and app launch. Interactive playback and the full YouTube-to-save-dialog flow still need a user test.

You can also open `Package.swift` in Xcode and run the `ClipAudio` executable target. Use the build script to produce an app you can open from Finder.

## Use

1. Paste a YouTube watch, short, or share URL.
2. Click Load video. The app downloads a temporary preview at up to 720p. Long videos may take a while and use substantial disk space.
3. Play, pause, or scrub the native video player.
4. Click Mark under In point and Out point to copy the current playhead position. You can type the times instead.
5. Click Preview clip to play the selection. Playback stops near the out point.
6. Choose an MP3 bitrate, then click Save MP3.
7. Choose a filename and folder in the Mac save dialog.

Times accept seconds, `MM:SS`, or `HH:MM:SS`. Fractional seconds are allowed, such as `01:23.500`. A bare `90.5` means 90.5 seconds. The out point must be after the in point and no later than the video's duration.

The video preview is a downloaded local file, not an embedded YouTube page. MP3 export uses the same file, so there is no second video download. Audio is re-encoded rather than copied. FFmpeg enables accurate seeking by default when transcoding. [FFmpeg documentation](https://ffmpeg.org/ffmpeg.html)

Preview stopping uses a periodic playback observer, not a sample-accurate boundary. Export uses the typed timestamps and FFmpeg seeking. MP3 encoding can add a small amount of padding, and playback applications may display slightly different durations.

## What is implemented

- SwiftUI window with an AVKit preview and a separate seek slider.
- Editable in and out points, including millisecond display.
- Clip playback, export cancellation, and command output.
- MP3 output at 128, 192, 256, or 320 kbps.
- Save dialog and Show in Finder.
- Homebrew tool discovery on Apple Silicon and Intel Macs.
- Bundled tool discovery for self-contained builds.
- Custom audio-download icon, packaged in macOS ICNS format.
- Temporary preview cleanup after replacement and normal app shutdown.
- Staged export so a cancelled encode does not overwrite an existing MP3.
- Daily yt-dlp self-update with one automatic retry when YouTube changes break a download.
- URL, timestamp, clip range, command construction, version, and update policy tests.
- CI check that updates an old yt-dlp release through the app itself.

## Restrictions and troubleshooting

Download only material you own or have permission to save. This app does not handle DRM, private videos, browser cookies, paid content, login requirements, or ongoing livestreams. It does not bypass access restrictions.

YouTube changes its player every few weeks, and some changes break older yt-dlp releases. The DMG build keeps yt-dlp current on its own:

- On first launch, the app copies its bundled yt-dlp to `~/Library/Application Support/YouTube to MP3 Converter/Tools/`. It runs that copy from then on. A signed app cannot rewrite files inside its own bundle, so the bundled copy stays as a fallback.
- At most once a day, on launch, the app runs `yt-dlp -U` on that copy. yt-dlp downloads the latest stable release from GitHub and checks it against the release's `SHA2-256SUMS` file before replacing the old file. yt-dlp finds the latest version through GitHub's API, which allows 60 anonymous requests an hour per IP address. If GitHub refuses, the app downloads `yt-dlp_macos` and `SHA2-256SUMS` from the release download links and verifies the checksum itself.
- If a download fails with an error that a newer yt-dlp may fix, the app forces an update and retries once. If yt-dlp is already current, the app says so. That usually means YouTube changed something and the yt-dlp fix has not shipped yet.
- Check tools also forces an update check.
- A newer app release with a newer bundled yt-dlp replaces an older managed copy.

The app downloads yt-dlp updates from GitHub and runs them. It does not download anything else. Deno and FFmpeg update only when you install a new app release. The yt-dlp challenge solver, yt-dlp-ejs, ships inside the yt-dlp executable and updates with it. [yt-dlp runtime announcement](https://github.com/yt-dlp/yt-dlp/issues/15012)

Development builds without bundled tools use Homebrew's yt-dlp, which cannot update itself. Update it with:

```sh
brew update
brew upgrade yt-dlp ffmpeg deno
```

The app requests H.264 video and M4A audio for native playback compatibility. If those formats are unavailable, it reports an error instead of silently downloading an incompatible preview. Audio export cannot improve the original source quality.

The app keeps only one completed preview. A failed replacement leaves the previous video loaded. Force quitting can leave `ClipAudio-*` folders in the system temporary directory. The app does not send your links or files to an app-specific server, but yt-dlp contacts YouTube and its delivery services.

Cancel interrupts the active command and sends termination after two seconds if needed. yt-dlp may launch FFmpeg for merging. Cancellation of that child during merging needs verification on macOS.

## Project layout

```text
Sources/ClipCore/                 URL and timestamp validation, export arguments
Sources/ClipAudio/                Mac UI, playback, subprocesses, tool discovery
Tests/ClipCoreTests/              Unit tests
Resources/Info.plist             App bundle metadata
scripts/build-app.sh             Build, test, bundle, and locally sign
scripts/package-dmg.sh           Build a self-contained installer disk image
scripts/prepare-tools.sh         Prepare standalone tools and source archives
scripts/test-bundled-tools.sh    Test the packaged encoder and merge operation
scripts/test-audio.sh            Offline FFmpeg integration test
scripts/make-icon.sh             Create the macOS icon from the included PNG
.github/workflows/               Manual Mac build workflow
```

## Verification

Run the core tests on a Mac with:

```sh
swift test
```

Run the offline conversion test with:

```sh
bash scripts/test-audio.sh
```

That test generates a short local video with a tone, exports a selected segment using the app's FFmpeg argument pattern, then checks its codec and duration. It needs FFmpeg, ffprobe, and Python 3. It does not test YouTube extraction, AVKit playback, the save dialog, or the app build.

The offline test passed in the development environment. It exported audio only in MP3 format, with a reported duration of 2.500000 seconds for a requested 2.500-second clip. The shell scripts also passed syntax checks, and the bundle metadata parsed successfully.

Before treating this as a finished app, verify a public video you have permission to download, playback and marking, a new export, overwrite behavior, invalid timestamps, cancellation during download and merging, cancellation during export, and normal shutdown cleanup.
