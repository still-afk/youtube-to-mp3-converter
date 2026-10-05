# Third-party software

The self-contained build includes yt-dlp, Deno, FFmpeg, and LAME. Exact release URLs and binary checksums are saved beside this file during packaging.

- yt-dlp's official macOS executable includes its own runtime and components. Its macOS executable is distributed under GPLv3 or later. Preserve upstream license notices when redistributing. [yt-dlp repository](https://github.com/yt-dlp/yt-dlp)
- Deno's repository includes its license and third-party notices. [Deno repository](https://github.com/denoland/deno)
- FFmpeg is built locally from the included source archive without GPL-specific configure flags, using a static LAME library. Upstream license files and configure output are copied into this folder. [FFmpeg legal information](https://ffmpeg.org/legal.html)
- LAME is built locally from the included source archive. [LAME project](https://lame.sourceforge.io/)

The source archives and `build-tools.sh` allow inspecting and rebuilding the FFmpeg and LAME tools. You can replace the tools in `Contents/Resources/Tools` and locally re-sign the app with `codesign --force --deep --sign - "YouTube to MP3 Converter.app"`.

This package is prepared for a private test build. Before public redistribution, review the complete upstream license and source requirements, including the dependencies inside the prebuilt yt-dlp and Deno executables. This file is not a declaration that every distribution requirement has been audited.
