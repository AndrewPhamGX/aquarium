// swift-tools-version: 6.0
import PackageDescription

var products: [Product] = [
    .library(name: "SpeciesData", targets: ["SpeciesData"]),
]

var targets: [Target] = [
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

#if os(iOS) || os(macOS) || os(tvOS) || os(visionOS)
products.append(.library(name: "Scene3D", targets: ["Scene3D"]))
targets.append(
    .target(
        name: "Scene3D",
        dependencies: ["SpeciesData"]
    )
)
#endif

let package = Package(
    name: "AquariumKit",
    platforms: [
        .iOS(.v18),
    ],
    products: products,
    targets: targets
)
