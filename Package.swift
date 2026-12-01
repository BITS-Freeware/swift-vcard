// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "VCard",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
    ],
    products: [
        .library(name: "VCard", targets: ["VCard"]),
    ],
    targets: [
        .target(name: "VCard"),
        .testTarget(name: "VCardTests", dependencies: ["VCard"]),
    ]
)
