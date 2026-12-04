# YouTube to MP3 Converter

Download the Apple Silicon DMG below, open it, and drag the app into Applications. This release includes its download and audio tools, so you do not need Terminal, Homebrew, Python, or Xcode to use it. The app has a custom audio-download icon.

## What's new in 0.3.0

The app now keeps yt-dlp up to date by itself. YouTube changes broke the yt-dlp copy in 0.2.0, which caused errors such as "n challenge solving failed" and "This video is not available." Version 0.3.0 checks for a yt-dlp update once a day. If a download fails in a way that a newer release may fix, it updates and retries once.

## Choose a download

- Download the file ending in `arm64.dmg` for an Apple Silicon Mac. This release does not include an Intel build.
- If you are unsure, open Apple menu > About This Mac. An Apple Chip entry means Apple Silicon, while an Intel Processor entry means Intel. [Apple's identification guide](https://support.apple.com/en-us/116943)

This build targets macOS 13 or later. It has been built and checked on a GitHub macOS 15 Apple Silicon runner, not on every supported macOS version.

## Install

1. Download the DMG for your Mac.
2. Open the DMG.
3. Drag YouTube to MP3 Converter onto the Applications shortcut.
4. Open the app from Applications.
5. Paste a YouTube video link and click Load video.
6. Set the in and out points, then click Save MP3.

The video downloads before you choose the clip. Long videos may take a while.

## First-launch warning

This is a private, locally signed build, not an Apple-notarized release. macOS may block its first launch.

If the warning says Apple cannot verify the developer or check the app for malicious software, review it before proceeding. For a trusted app, Apple's documented steps are to try opening it, go to System Settings > Privacy & Security, click Open Anyway, and confirm Open. Future launches should use the normal app icon. [Apple's opening guidance](https://support.apple.com/en-gb/102445)

Do not override a warning that says the app is damaged or contains known malware. Report that message so the package can be checked. [Apple's security warning guidance](https://support.apple.com/en-gb/102445)

No Terminal commands are needed for installation or normal use. A notarized release would require Developer ID signing and Apple's notarization service. [Apple's distribution guidance](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

## Limits

This is an early build. Automated checks cover core URL and timestamp rules, yt-dlp self-update from an older release, selected MP3 export, video-track merging, bundled tool launch, app launch, and DMG integrity. Interactive playback, YouTube extraction, saving through the Mac dialog, and behavior on the recipient's Mac still need a user test.

Download only videos you own or have permission to save. Private, paid, restricted, and ongoing live videos are not supported. The repository is private, so GitHub downloads require an account with access. You can also send the DMG file directly.
