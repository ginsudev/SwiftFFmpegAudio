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
            url: "https://github.com/ginsudev/SwiftFFmpegAudio/releases/download/7.1.1-1/FFmpegAudio.xcframework.zip",
            checksum: "7bea0fce3048a7cd0151d4f218dbc205336a224ffeefe92da6133a969c3384d5"
        ),
        .testTarget(
            name: "FFmpegAudioTests",
            dependencies: ["FFmpegAudio"]
        ),
    ]
)
