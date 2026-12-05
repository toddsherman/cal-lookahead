// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "CalLookahead",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "CalLookaheadCore", targets: ["CalLookaheadCore"]),
        .executable(name: "CalLookahead", targets: ["CalLookahead"])
    ],
    targets: [
        .target(
            name: "CalLookaheadCore",
            path: "Sources/CalLookaheadCore"
        ),
        .executableTarget(
            name: "CalLookahead",
            dependencies: ["CalLookaheadCore"],
            path: "Sources/CalLookahead"
        ),
        .testTarget(
            name: "CalLookaheadTests",
            dependencies: ["CalLookaheadCore"],
            path: "Tests/CalLookaheadTests"
        )
    ]
)
