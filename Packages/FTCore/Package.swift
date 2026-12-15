// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FTCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "FTCore", targets: ["FTCore"]),
    ],
    targets: [
        .target(name: "FTCore"),
        .testTarget(name: "FTCoreTests", dependencies: ["FTCore"]),
    ]
)
