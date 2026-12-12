// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CigrateCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CigrateCore", targets: ["CigrateCore"]),
    ],
    targets: [
        .target(name: "CigrateCore"),
        .testTarget(name: "CigrateCoreTests", dependencies: ["CigrateCore"]),
    ]
)
