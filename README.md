# SwiftFFmpegAudio

Stripped, audio-only **LGPLv2.1+** `FFmpegAudio.xcframework` for Apple platforms (iOS `arm64`, iOS Simulator `arm64` + `x86_64`, macOS `arm64` + `x86_64`), built from upstream FFmpeg with zero external C dependencies.

## Included Libraries

Merged into a single dynamic `FFmpegAudio.framework`:
- `libavformat` (audio container demuxers only, no network stack)
- `libavcodec` (native LGPL audio decoders & parsers only, no video codecs)
- `libavutil`
- `libswresample`

## Usage

```swift
dependencies: [
    .package(url: "https://github.com/ginsudev/SwiftFFmpegAudio.git", from: "7.1.1-1"),
]
```

## Releasing a New Version

Trigger the **Build & Release FFmpegAudio** workflow from the GitHub Actions tab (or via `gh workflow run release.yml -f ffmpeg_version=7.1.1 -f release_tag=7.1.1-1`).

## License

Built with `--disable-gpl --disable-nonfree --disable-version3`. Distributed under the **GNU Lesser General Public License v2.1 or later (LGPLv2.1+)**.
