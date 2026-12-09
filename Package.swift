// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwiftVibe",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "SwiftVibe", targets: ["SwiftVibe"])
    ],
    targets: [
        .executableTarget(
            name: "SwiftVibe",
            path: "Sources/SwiftVibe",
            resources: [
                .process("Resources")
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Security")
            ]
        )
    ],
    swiftLanguageModes: [.v6]
)
