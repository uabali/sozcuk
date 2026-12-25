// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sozcuk",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "SozcukCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "Sozcuk", dependencies: ["SozcukCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "SozcukCoreTests", dependencies: ["SozcukCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
