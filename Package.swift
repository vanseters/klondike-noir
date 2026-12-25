// swift-tools-version:5.9
import PackageDescription

var products: [Product] = [
    .library(name: "KlondikeCore", targets: ["KlondikeCore"]),
]

var targets: [Target] = [
    // Pure-Swift game rules, stats, layout and art data. No UI dependencies; shared by both apps.
    .target(name: "KlondikeCore"),
    .testTarget(name: "KlondikeCoreTests", dependencies: ["KlondikeCore"]),
]

#if os(Linux)
// The GTK 4 app for Linux.
products.append(.executable(name: "klondike-noir", targets: ["KlondikeLinux"]))
targets += [
    .systemLibrary(name: "CGtk4", pkgConfig: "gtk4", providers: [.apt(["libgtk-4-dev"])]),
    .systemLibrary(name: "CPulseSimple", pkgConfig: "libpulse-simple", providers: [.apt(["libpulse-dev"])]),
    .executableTarget(name: "KlondikeLinux", dependencies: ["KlondikeCore", "CGtk4", "CPulseSimple"]),
    .testTarget(name: "KlondikeLinuxTests", dependencies: ["KlondikeLinux", "KlondikeCore"]),
]
#else
// The SwiftUI macOS app.
products.append(.executable(name: "KlondikeNoir", targets: ["KlondikeNoir"]))
targets.append(.executableTarget(name: "KlondikeNoir", dependencies: ["KlondikeCore"]))
#endif

let package = Package(name: "KlondikeNoir", platforms: [.macOS(.v13)], products: products, targets: targets)
