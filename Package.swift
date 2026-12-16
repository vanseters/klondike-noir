// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "KlondikeNoir",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "KlondikeNoir", targets: ["KlondikeNoir"]),
        .library(name: "KlondikeCore", targets: ["KlondikeCore"]),
    ],
    targets: [
        // Pure-Swift game rules. No UI dependencies, so it also builds and tests on Linux.
        .target(name: "KlondikeCore"),
        // The SwiftUI macOS app.
        .executableTarget(name: "KlondikeNoir", dependencies: ["KlondikeCore"]),
        .testTarget(name: "KlondikeCoreTests", dependencies: ["KlondikeCore"]),
    ]
)
