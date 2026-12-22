// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "TidyEngine",
    platforms: [.macOS(.v15)],
    products: [.library(name: "TidyEngine", targets: ["TidyEngine"])],
    targets: [
        .target(name: "TidyEngine", swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "TidyEngineTests", dependencies: ["TidyEngine"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
