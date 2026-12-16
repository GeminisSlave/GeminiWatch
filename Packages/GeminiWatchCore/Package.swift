// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "GeminiWatchCore",
    platforms: [
        .watchOS(.v10),
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "GeminiWatchCore",
            targets: ["GeminiWatchCore"]
        )
    ],
    targets: [
        .target(
            name: "GeminiWatchCore",
            path: "Sources/GeminiWatchCore",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "GeminiWatchCoreTests",
            dependencies: ["GeminiWatchCore"],
            path: "Tests/GeminiWatchCoreTests",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        )
    ]
)
