// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "LiveTradingKit",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "TradingLive", targets: ["TradingLive"]),
        .library(name: "TradingUI", targets: ["TradingUI"])
    ],
    targets: [
        .target(
            name: "TradingLive",
            resources: [
                .process("Presentation/Resources")
            ],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "TradingUI",
            dependencies: ["TradingLive"],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "TradingLiveTests",
            dependencies: ["TradingLive"]
        ),
        .testTarget(
            name: "TradingCacheIntegrationTests",
            dependencies: ["TradingLive"]
        ),
        .testTarget(
            name: "TradingAPIEndToEndTests",
            dependencies: ["TradingLive"]
        )
    ]
)
