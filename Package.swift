// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ClipAudio",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "ClipAudio", targets: ["ClipAudio"])],
    targets: [
        .target(name: "ClipCore"),
        .executableTarget(name: "ClipAudio", dependencies: ["ClipCore"]),
        .testTarget(name: "ClipCoreTests", dependencies: ["ClipCore"])
    ]
)
