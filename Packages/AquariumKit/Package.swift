// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AquariumKit",
    platforms: [
        .iOS(.v18),
    ],
    products: [
        .library(name: "SpeciesData", targets: ["SpeciesData"]),
    ],
    targets: [
        .target(
            name: "SpeciesData",
            resources: [
                .process("Resources"),
            ]
        ),
        .testTarget(
            name: "SpeciesDataTests",
            dependencies: ["SpeciesData"]
        ),
    ]
)
