// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwiftFFmpegAudio",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(
            name: "FFmpegAudio",
            targets: ["FFmpegAudio"]
        ),
    ],
    targets: [
        .binaryTarget(
            name: "FFmpegAudio",
            url: "https://github.com/ginsudev/SwiftFFmpegAudio/releases/download/7.1.1/FFmpegAudio.xcframework.zip",
            checksum: "2e36817d678f57f2be4d31ce343722f0a958baa466dad1d0b262d7a0adc27c67"
        ),
        .testTarget(
            name: "FFmpegAudioTests",
            dependencies: ["FFmpegAudio"]
        ),
    ]
)
