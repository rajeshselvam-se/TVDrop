// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ADBKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "ADBKit",
            targets: ["ADBKit"]
        )
    ],
    targets: [
        .target(
            name: "ADBKit",
            path: "Sources/ADBKit"
        ),
        .testTarget(
            name: "ADBKitTests",
            dependencies: ["ADBKit"],
            path: "Tests/ADBKitTests"
        )
    ]
)
