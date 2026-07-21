// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "CascadeEngine",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CascadeEngine", targets: ["CascadeEngine"])
    ],
    targets: [
        .target(name: "CascadeEngine"),
        .testTarget(
            name: "CascadeEngineTests",
            dependencies: ["CascadeEngine"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
