// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SwiftVibe",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v13)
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
    ]
)
