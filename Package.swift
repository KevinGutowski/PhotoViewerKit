// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "PhotoViewerKit",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "PhotoViewerKit",
            targets: ["PhotoViewerKit"]
        )
    ],
    targets: [
        .target(name: "PhotoViewerKit"),
        .testTarget(
            name: "PhotoViewerKitTests",
            dependencies: ["PhotoViewerKit"]
        )
    ]
)
