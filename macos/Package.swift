// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Huecast",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        // the sky engine, also used by the iOS app (../ios)
        .library(name: "HuecastCore", targets: ["HuecastCore"]),
        .executable(name: "Huecast", targets: ["Huecast"]),
    ],
    targets: [
        // The sky engine: palette, conditions, forecast. No UI, so it also
        // builds and tests on Linux
        .target(name: "HuecastCore"),
        // The macOS app (SwiftUI + AppKit)
        .executableTarget(name: "Huecast", dependencies: ["HuecastCore"]),
        .testTarget(name: "HuecastCoreTests", dependencies: ["HuecastCore"]),
    ]
)
