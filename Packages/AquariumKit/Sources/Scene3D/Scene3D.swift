import Foundation
import RealityKit
import SpeciesData
#if canImport(UIKit)
import UIKit
#endif

public enum Scene3D {
    public static let rootName = "aquarium-scene"
    public static let fishName = "placeholder-fish"

    @MainActor
    public static func makeScene(tank: Tank, species: [Species]) -> Entity {
        SwimComponent.registerComponent()

        let root = Entity()
        root.name = rootName

        let bounds = TankLayout.outerBoundsMeters(for: tank)
        let length = Float(bounds.length)
        let height = Float(bounds.height)
        let width = Float(bounds.width)
        let glass = Float(TankLayout.meters(fromInches: TankLayout.glassThicknessIn))

        root.addChild(makeGlass(length: length, height: height, width: width, thickness: glass))
        root.addChild(makeWater(length: length, height: height, width: width, thickness: glass))
        root.addChild(makeSubstrate(length: length, width: width, thickness: glass))

        let speciesByID = Dictionary(uniqueKeysWithValues: species.map { ($0.id, $0) })
        var fishIndex = 0
        for item in tank.stock {
            guard item.count > 0 else { continue }
            let adultLengthIn = speciesByID[item.speciesId]?.adultLengthIn ?? 3.0
            for _ in 0..<item.count {
                let fish = makeFish(lengthIn: adultLengthIn)
                let pose = FishSwimPath.pose(
                    at: Double(fishIndex) * 1.7,
                    tank: tank,
                    fishLengthIn: adultLengthIn
                )
                apply(pose: pose, to: fish, tank: tank)
                fish.components.set(
                    SwimComponent(
                        elapsed: Double(fishIndex) * 1.7,
                        fishLengthIn: adultLengthIn,
                        tank: tank
                    )
                )
                root.addChild(fish)
                fishIndex += 1
            }
        }

        return root
    }

    @MainActor
    public static func updateSwimming(in root: Entity, deltaTime: TimeInterval) {
        for child in root.children {
            guard var swim = child.components[SwimComponent.self] else { continue }
            swim.elapsed += deltaTime
            child.components.set(swim)
            let pose = FishSwimPath.pose(
                at: swim.elapsed,
                tank: swim.tank,
                fishLengthIn: swim.fishLengthIn
            )
            apply(pose: pose, to: child, tank: swim.tank)
            if let tail = child.findEntity(named: "tail") {
                let wag = Float(sin(swim.elapsed * 10) * PlaceholderFishGeometry.tailWagRadians)
                tail.orientation = simd_quatf(angle: wag, axis: [0, 1, 0])
            }
        }
    }

    @MainActor
    private static func apply(pose: FishPose, to fish: Entity, tank: Tank) {
        let position = SIMD3<Float>(
            Float(TankLayout.meters(fromInches: pose.x)),
            Float(TankLayout.meters(fromInches: pose.y)),
            Float(TankLayout.meters(fromInches: pose.z))
        )
        let lookAhead = FishSwimPath.pose(
            at: (fish.components[SwimComponent.self]?.elapsed ?? 0) + 0.05,
            tank: tank,
            fishLengthIn: fish.components[SwimComponent.self]?.fishLengthIn ?? 3
        )
        let target = SIMD3<Float>(
            Float(TankLayout.meters(fromInches: lookAhead.x)),
            Float(TankLayout.meters(fromInches: lookAhead.y)),
            Float(TankLayout.meters(fromInches: lookAhead.z))
        )
        fish.look(at: target, from: position, relativeTo: fish.parent, forward: .positiveZ)
    }

    @MainActor
    private static func makeGlass(length: Float, height: Float, width: Float, thickness: Float) -> Entity {
        let glass = Entity()
        glass.name = "glass"
        let material = glassMaterial()

        func pane(size: SIMD3<Float>, position: SIMD3<Float>) -> ModelEntity {
            let entity = ModelEntity(
                mesh: .generateBox(width: size.x, height: size.y, depth: size.z),
                materials: [material]
            )
            entity.position = position
            return entity
        }

        glass.addChild(pane(
            size: [length, thickness, width],
            position: [0, thickness / 2, 0]
        ))
        glass.addChild(pane(
            size: [length, height, thickness],
            position: [0, height / 2, width / 2 - thickness / 2]
        ))
        glass.addChild(pane(
            size: [length, height, thickness],
            position: [0, height / 2, -(width / 2 - thickness / 2)]
        ))
        glass.addChild(pane(
            size: [thickness, height, width],
            position: [length / 2 - thickness / 2, height / 2, 0]
        ))
        glass.addChild(pane(
            size: [thickness, height, width],
            position: [-(length / 2 - thickness / 2), height / 2, 0]
        ))
        return glass
    }

    @MainActor
    private static func makeWater(length: Float, height: Float, width: Float, thickness: Float) -> Entity {
        let waterHeight = height - thickness * 2
        let water = ModelEntity(
            mesh: .generateBox(
                width: length - thickness * 2,
                height: waterHeight,
                depth: width - thickness * 2
            ),
            materials: [waterMaterial()]
        )
        water.name = "water"
        water.position = [0, thickness + waterHeight / 2, 0]
        return water
    }

    @MainActor
    private static func makeSubstrate(length: Float, width: Float, thickness: Float) -> Entity {
        let substrateHeight = thickness * 2
        let substrate = ModelEntity(
            mesh: .generateBox(
                width: length - thickness * 2,
                height: substrateHeight,
                depth: width - thickness * 2
            ),
            materials: [substrateMaterial()]
        )
        substrate.name = "substrate"
        substrate.position = [0, thickness + substrateHeight / 2, 0]
        return substrate
    }

    @MainActor
    private static func makeFish(lengthIn: Double) -> Entity {
        let length = Float(TankLayout.meters(fromInches: lengthIn))
        let width = length * Float(PlaceholderFishGeometry.bodyWidthFactor)
        let height = length * Float(PlaceholderFishGeometry.bodyHeightFactor)

        let fish = Entity()
        fish.name = fishName

        let body = ModelEntity(
            mesh: .generateSphere(radius: 0.5),
            materials: [fishMaterial()]
        )
        body.name = "body"
        body.scale = [width, height, length * Float(PlaceholderFishGeometry.bodyLengthFactor)]
        fish.addChild(body)

        let tail = ModelEntity(
            mesh: .generateSphere(radius: 0.5),
            materials: [fishMaterial()]
        )
        tail.name = "tail"
        tail.scale = [
            width * Float(PlaceholderFishGeometry.tailWidthFactor),
            height * Float(PlaceholderFishGeometry.tailHeightFactor),
            length * Float(PlaceholderFishGeometry.tailLengthFactor),
        ]
        tail.position = [0, 0, -length * Float(PlaceholderFishGeometry.tailOffsetFactor)]
        fish.addChild(tail)

        let eyeOffsetX = width * Float(PlaceholderFishGeometry.eyeOffsetXFactor)
        for sign: Float in [-1, 1] {
            let eye = ModelEntity(
                mesh: .generateSphere(radius: length * Float(PlaceholderFishGeometry.eyeRadiusFactor)),
                materials: [eyeMaterial()]
            )
            eye.position = [
                sign * eyeOffsetX,
                height * Float(PlaceholderFishGeometry.eyeOffsetYFactor),
                length * Float(PlaceholderFishGeometry.eyeOffsetZFactor),
            ]
            fish.addChild(eye)
        }

        return fish
    }

    @MainActor
    private static func glassMaterial() -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color(red: 0.75, green: 0.88, blue: 0.95, alpha: 1))
        material.roughness = .init(floatLiteral: 0.05)
        material.metallic = .init(floatLiteral: 0)
        material.blending = .transparent(opacity: .init(floatLiteral: 0.18))
        return material
    }

    @MainActor
    private static func waterMaterial() -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color(red: 0.15, green: 0.45, blue: 0.7, alpha: 1))
        material.roughness = .init(floatLiteral: 0.1)
        material.metallic = .init(floatLiteral: 0)
        material.blending = .transparent(opacity: .init(floatLiteral: 0.22))
        return material
    }

    @MainActor
    private static func substrateMaterial() -> SimpleMaterial {
        SimpleMaterial(color: color(red: 0.76, green: 0.68, blue: 0.45, alpha: 1), isMetallic: false)
    }

    @MainActor
    private static func fishMaterial() -> SimpleMaterial {
        SimpleMaterial(color: color(red: 0.95, green: 0.45, blue: 0.12, alpha: 1), isMetallic: false)
    }

    @MainActor
    private static func eyeMaterial() -> SimpleMaterial {
        SimpleMaterial(color: color(red: 0.05, green: 0.05, blue: 0.05, alpha: 1), isMetallic: false)
    }

    private static func color(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) -> UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: alpha)
    }
}

struct SwimComponent: Component {
    var elapsed: TimeInterval
    var fishLengthIn: Double
    var tank: Tank
}
