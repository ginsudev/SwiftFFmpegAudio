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
            path: "build/FFmpegAudio.xcframework"
        ),
        .testTarget(
            name: "FFmpegAudioTests",
            dependencies: ["FFmpegAudio"]
        ),
    ]
)
