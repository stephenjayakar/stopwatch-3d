// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Stopwatch3D",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "Stopwatch3DCore", targets: ["Stopwatch3DCore"]),
        .executable(name: "Stopwatch3D", targets: ["Stopwatch3D"])
    ],
    targets: [
        .target(
            name: "Stopwatch3DCore"
        ),
        .executableTarget(
            name: "Stopwatch3D",
            dependencies: ["Stopwatch3DCore"],
            resources: [
                .copy("Resources/OceanShaders.metal")
            ]
        ),
        .testTarget(
            name: "Stopwatch3DCoreTests",
            dependencies: ["Stopwatch3DCore"]
        )
    ]
)
