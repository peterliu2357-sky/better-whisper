// swift-tools-version: 5.9
import PackageDescription

// Compares ways of transcribing Chinese, English and mixed speech with the model the iPhone uses.
// Run on a Mac: swift run -c release LanguageBench <huggingface folder> <folder of 16 kHz wav files>
let package = Package(
    name: "LanguageBench",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/argmax-oss-swift", exact: "1.1.1"),
        .package(path: "../../Packages/WisperCore"),
    ],
    targets: [
        .executableTarget(name: "LanguageBench", dependencies: [
            .product(name: "WhisperKit", package: "argmax-oss-swift"),
            .product(name: "WisperCore", package: "WisperCore"),
        ]),
    ]
)
