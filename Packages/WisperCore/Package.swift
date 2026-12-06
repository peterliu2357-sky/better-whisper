// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WisperCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "WisperCore", targets: ["WisperCore"])],
    targets: [
        .target(name: "WisperCore"),
        .testTarget(name: "WisperCoreTests", dependencies: ["WisperCore"]),
    ]
)
