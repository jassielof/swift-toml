// swift-tools-version: 6.0

import PackageDescription

let swiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),
]

let package = Package(
    name: "TOML",
    products: [
        // The umbrella product: `import TOML` gives you everything.
        .library(name: "TOML", targets: ["TOML"]),
        // Focused products for clients that want a smaller surface.
        .library(name: "TOMLCore", targets: ["TOMLCore"]),
        .library(name: "TOMLCoding", targets: ["TOMLCoding"]),
        // Executables used by the `toml-test` conformance suite.
        .executable(name: "toml-test-decoder", targets: ["TOMLTestDecoder"]),
        .executable(name: "toml-test-encoder", targets: ["TOMLTestEncoder"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-docc-plugin", from: "1.4.0"),
    ],
    targets: [
        // Value model, parser and serializer. Depends on the standard library only.
        .target(
            name: "TOMLCore",
            swiftSettings: swiftSettings
        ),
        // `Codable` integration (`TOMLEncoder` / `TOMLDecoder`).
        .target(
            name: "TOMLCoding",
            dependencies: ["TOMLCore"],
            swiftSettings: swiftSettings
        ),
        // Umbrella module re-exporting `TOMLCore` and `TOMLCoding`.
        .target(
            name: "TOML",
            dependencies: ["TOMLCore", "TOMLCoding"],
            swiftSettings: swiftSettings
        ),

        // Internal helpers shared by the conformance executables and tests:
        // a tiny JSON reader/writer and the `toml-test` tagged-JSON mapping.
        .target(
            name: "TOMLTestSupport",
            dependencies: ["TOMLCore"],
            swiftSettings: swiftSettings
        ),
        .executableTarget(
            name: "TOMLTestDecoder",
            dependencies: ["TOMLCore", "TOMLTestSupport"],
            swiftSettings: swiftSettings
        ),
        .executableTarget(
            name: "TOMLTestEncoder",
            dependencies: ["TOMLCore", "TOMLTestSupport"],
            swiftSettings: swiftSettings
        ),

        .testTarget(
            name: "TOMLCoreTests",
            dependencies: ["TOMLCore"],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "TOMLCodingTests",
            dependencies: ["TOMLCoding", "TOMLCore"],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "ConformanceTests",
            dependencies: ["TOMLCore", "TOMLTestSupport"],
            swiftSettings: swiftSettings
        ),
    ]
)
