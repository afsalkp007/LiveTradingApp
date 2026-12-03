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
        .library(name: "TradingDomain", targets: ["TradingDomain"]),
        .library(name: "TradingNetworking", targets: ["TradingNetworking"]),
        .library(name: "TradingPersistence", targets: ["TradingPersistence"]),
        .library(name: "TradingPresentation", targets: ["TradingPresentation"]),
        .library(name: "TradingUI", targets: ["TradingUI"])
    ],
    targets: [
        .target(
            name: "TradingDomain",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "TradingNetworking",
            dependencies: ["TradingDomain"],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "TradingPersistence",
            dependencies: ["TradingDomain"],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "TradingPresentation",
            dependencies: ["TradingDomain"],
            resources: [
                .process("Resources")
            ],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "TradingUI",
            dependencies: ["TradingDomain", "TradingPresentation"],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "TradingDomainTests",
            dependencies: ["TradingDomain"]
        ),
        .testTarget(
            name: "TradingNetworkingTests",
            dependencies: ["TradingNetworking", "TradingDomain"]
        ),
        .testTarget(
            name: "TradingPersistenceTests",
            dependencies: ["TradingPersistence", "TradingDomain"]
        ),
        .testTarget(
            name: "TradingPresentationTests",
            dependencies: ["TradingPresentation", "TradingDomain"]
        ),
        .testTarget(
            name: "TradingAPIEndToEndTests",
            dependencies: ["TradingNetworking", "TradingDomain"]
        )
    ]
)

