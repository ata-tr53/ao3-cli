// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "ao3-cli",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "ao3", targets: ["ao3"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.5.0"),
        .package(url: "https://github.com/ata-tr53/AO3Kit.git", .upToNextMinor(from: "0.3.0")),
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.14.0"),
    ],
    targets: [
        .executableTarget(
            name: "ao3",
            dependencies: [
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "AO3Kit", package: "AO3Kit"),
                .product(name: "SwiftSoup", package: "SwiftSoup"),
            ]
        ),
        .testTarget(
            name: "ao3Tests",
            dependencies: ["ao3"]
        ),
    ]
)
