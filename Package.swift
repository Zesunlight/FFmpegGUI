// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "FFmpegGUI",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "FFmpegKit",
            path: "Sources/FFmpegKit",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "FFmpegGUI",
            dependencies: ["FFmpegKit"],
            path: "Sources/FFmpegGUI",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "FFmpegKitTests",
            dependencies: ["FFmpegKit"],
            path: "Tests/FFmpegKitTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)