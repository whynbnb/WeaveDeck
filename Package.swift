// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WeaveDeck",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "WeaveDeck", targets: ["WeaveDeck"])
    ],
    targets: [
        .executableTarget(
            name: "WeaveDeck",
            path: "Sources/WeaveDeck",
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
