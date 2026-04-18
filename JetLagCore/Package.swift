// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JetLagCore",
    platforms: [
        .iOS("26.0"),
        .watchOS("26.0"),
        .macOS("26.0")
    ],
    products: [
        .library(name: "JetLagCore", targets: ["JetLagCore"])
    ],
    targets: [
        .target(name: "JetLagCore"),
        .testTarget(name: "JetLagCoreTests", dependencies: ["JetLagCore"])
    ]
)
