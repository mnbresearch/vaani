// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Vaani",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Vaani", targets: ["Vaani"]),
        .library(name: "VaaniCore", targets: ["VaaniCore"]),
    ],
    targets: [
        .target(name: "VaaniCore"),
        .executableTarget(
            name: "Vaani",
            dependencies: ["VaaniCore"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .linkedFramework("AppKit"), .linkedFramework("AVFoundation"),
                .linkedFramework("Speech"), .linkedFramework("ApplicationServices"),
            ]),
        .testTarget(name: "VaaniCoreTests", dependencies: ["VaaniCore"]),
    ]
)
