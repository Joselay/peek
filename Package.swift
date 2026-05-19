// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "peek",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "Peek", targets: ["Peek"]),
        .library(name: "PeekCore", targets: ["PeekCore"])
    ],
    targets: [
        .target(name: "PeekCore"),
        .executableTarget(
            name: "Peek",
            dependencies: ["PeekCore"]
        )
    ]
)
