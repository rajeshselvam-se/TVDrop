// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "RepositoryKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "RepositoryKit",
            targets: ["RepositoryKit"]
        )
    ],
    targets: [
        .target(
            name: "RepositoryKit",
            path: "Sources/RepositoryKit"
        ),
        .testTarget(
            name: "RepositoryKitTests",
            dependencies: ["RepositoryKit"],
            path: "Tests/RepositoryKitTests"
        )
    ]
)
