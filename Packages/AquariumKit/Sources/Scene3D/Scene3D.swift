import Foundation
import RealityKit
import SpeciesData
#if canImport(UIKit)
import UIKit
#endif

public enum Scene3D {
    public static let rootName = "aquarium-scene"
    public static let shrimpName = "shrimp"

    @MainActor
    public static func makeScene(tank: Tank, creatures: [Creature]) -> Entity {
        CrawlComponent.registerComponent()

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
        root.addChild(makeMoss(thickness: glass))

        let creaturesByID = Dictionary(uniqueKeysWithValues: creatures.map { ($0.id, $0) })
        var colonyCount = 0
        var look = ShrimpLookCatalog.cherry
        for item in tank.stock {
            guard item.count > 0, let creature = creaturesByID[item.speciesId] ?? ShrimpLookCatalog.creature(id: item.speciesId) else {
                continue
            }
            look = creature
            colonyCount += item.count
        }
        if colonyCount == 0 {
            colonyCount = ShrimpLookCatalog.defaultColonyCount
        }

        let colony = ShrimpColony(
            count: colonyCount,
            tank: tank,
            lengthIn: look.adultSizeIn,
            locomotion: look.locomotion,
            moss: .starter
        )
        root.components.set(CrawlComponent(colony: colony, look: look))

        let meshes = ShrimpMeshes(look: shrimpLook(look))
        for index in colony.poses.indices {
            let shrimp = makeShrimp(look: look, meshes: meshes)
            shrimp.name = "\(shrimpName)-\(index)"
            apply(pose: colony.poses[index], to: shrimp)
            root.addChild(shrimp)
        }
        return root
    }

    @MainActor
    public static func updateCrawling(in root: Entity, deltaTime: TimeInterval) {
        guard var crawl = root.components[CrawlComponent.self] else { return }
        crawl.colony.step(deltaTime: deltaTime)
        root.components.set(crawl)
        for (index, pose) in crawl.colony.poses.enumerated() {
            guard let shrimp = root.findEntity(named: "\(shrimpName)-\(index)") else { continue }
            apply(pose: pose, to: shrimp)
        }
    }

    @MainActor
    private static func apply(pose: ShrimpPose, to shrimp: Entity) {
        shrimp.position = [
            Float(TankLayout.meters(fromInches: pose.x)),
            Float(TankLayout.meters(fromInches: pose.y)),
            Float(TankLayout.meters(fromInches: pose.z)),
        ]
        let yaw = simd_quatf(angle: Float(pose.headingRadians), axis: [0, 1, 0])
        switch pose.surface {
        case .substrate, .moss:
            shrimp.orientation = yaw
        case .glassRight:
            shrimp.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1]) * yaw
        case .glassLeft:
            shrimp.orientation = simd_quatf(angle: -.pi / 2, axis: [0, 0, 1]) * yaw
        case .glassFront:
            shrimp.orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0]) * yaw
        case .glassBack:
            shrimp.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0]) * yaw
        }

        if let tail = shrimp.findEntity(named: "tail") {
            tail.orientation = simd_quatf(angle: Float(pose.tailCurl) * 0.9, axis: [1, 0, 0])
        }
        for side: Float in [-1, 1] {
            if let antenna = shrimp.findEntity(named: side < 0 ? "antenna-left" : "antenna-right") {
                antenna.orientation = simd_quatf(angle: Float(pose.antennaTwitch) * 0.25, axis: [0, 1, 0])
            }
        }
        for legIndex in 0..<6 {
            guard let leg = shrimp.findEntity(named: "leg-\(legIndex)") else { continue }
            let swing = Float(sin(pose.legPhase + Double(legIndex))) * 0.35
            leg.orientation = simd_quatf(angle: swing, axis: [1, 0, 0])
        }
    }

    @MainActor
    private static func makeShrimp(look: Creature, meshes: ShrimpMeshes) -> Entity {
        let shrimp = Entity()
        let bodyLook = shrimpLook(look)
        let length = Float(TankLayout.meters(fromInches: look.adultSizeIn))
        let bodyMaterial = material(hex: bodyLook.baseColor, translucency: bodyLook.translucency)
        let finMaterial = material(hex: bodyLook.resolvedFinColor, translucency: min(1, bodyLook.translucency + 0.08))

        let head = ModelEntity(mesh: meshes.sphere, materials: [bodyMaterial])
        head.scale = [length * 0.28, length * 0.24, length * 0.34]
        head.position = [0, length * 0.08, length * 0.28]
        shrimp.addChild(head)

        let rostrum = ModelEntity(mesh: meshes.sphere, materials: [bodyMaterial])
        rostrum.scale = [length * 0.06, length * 0.05, length * 0.16]
        rostrum.position = [0, length * 0.06, length * 0.48]
        shrimp.addChild(rostrum)

        for eyeSide: Float in [-1, 1] {
            let eye = ModelEntity(mesh: meshes.sphere, materials: [meshes.eyeMaterial])
            eye.scale = SIMD3(repeating: length * 0.07)
            eye.position = [eyeSide * length * 0.1, length * 0.14, length * 0.36]
            shrimp.addChild(eye)
        }

        let segments = max(1, bodyLook.segmentCount)
        for segment in 0..<segments {
            let t = Float(segment) / Float(segments)
            let piece = ModelEntity(mesh: meshes.sphere, materials: [bodyMaterial])
            let taper = 1 - t * 0.45
            piece.scale = [length * 0.22 * taper, length * 0.18 * taper, length * 0.16]
            piece.position = [0, length * (0.10 + 0.04 * sin(t * .pi)), length * (0.12 - t * 0.55)]
            shrimp.addChild(piece)
            addPattern(bodyLook, segment: segment, length: length, to: piece, meshes: meshes)
        }

        let tail = Entity()
        tail.name = "tail"
        tail.position = [0, length * 0.06, -length * 0.48]
        for paddle in 0..<5 {
            let fan = ModelEntity(mesh: meshes.sphere, materials: [finMaterial])
            let spread = Float(paddle - 2) * Float(bodyLook.tailFan) * 0.18
            fan.scale = [length * 0.05, length * 0.02, length * Float(bodyLook.tailFan) * 0.45]
            fan.position = [spread * length, 0, -length * 0.08]
            tail.addChild(fan)
        }
        shrimp.addChild(tail)

        for side: Float in [-1, 1] {
            let antenna = ModelEntity(mesh: meshes.cylinder, materials: [finMaterial])
            antenna.name = side < 0 ? "antenna-left" : "antenna-right"
            let antennaLength = length * Float(bodyLook.antennaLength)
            antenna.scale = [length * 0.015 / 0.01, antennaLength / 0.02, length * 0.015 / 0.01]
            antenna.position = [side * length * 0.04, length * 0.12, length * 0.42 + antennaLength * 0.35]
            antenna.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            shrimp.addChild(antenna)
        }

        for legIndex in 0..<6 {
            let leg = ModelEntity(mesh: meshes.cylinder, materials: [finMaterial])
            leg.name = "leg-\(legIndex)"
            let side: Float = legIndex < 3 ? -1 : 1
            leg.scale = [length * 0.012 / 0.01, length * 0.16 / 0.02, length * 0.012 / 0.01]
            leg.position = [side * length * 0.12, -length * 0.02, length * (0.16 - Float(legIndex % 3) * 0.12)]
            shrimp.addChild(leg)
        }
        return shrimp
    }

    @MainActor
    private static func addPattern(
        _ look: ShrimpLook,
        segment: Int,
        length: Float,
        to piece: ModelEntity,
        meshes: ShrimpMeshes
    ) {
        for pattern in look.patterns {
            let mark = ModelEntity(
                mesh: meshes.sphere,
                materials: [material(hex: pattern.color, translucency: look.translucency)]
            )
            switch pattern.kind {
            case .stripe:
                mark.scale = [length * 0.04, length * 0.03, length * 0.14]
                mark.position = [length * 0.1, length * 0.02, 0]
            case .spots:
                mark.scale = SIMD3(repeating: length * 0.05)
                mark.position = [length * 0.08, 0, length * 0.02]
            case .band:
                mark.scale = [length * 0.24, length * 0.16, length * 0.05]
                mark.position = [0, 0, 0]
            case .solid:
                continue
            }
            if pattern.region == .front, segment > 1 { continue }
            if pattern.region == .rear, segment < 3 { continue }
            piece.addChild(mark)
        }
    }

    private static func shrimpLook(_ creature: Creature) -> ShrimpLook {
        if case .shrimp(let look) = creature.appearance {
            return look
        }
        if case .shrimp(let look) = ShrimpLookCatalog.cherry.appearance {
            return look
        }
        preconditionFailure("Cherry shrimp look is required.")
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

        glass.addChild(pane(size: [length, thickness, width], position: [0, thickness / 2, 0]))
        glass.addChild(pane(size: [length, height, thickness], position: [0, height / 2, width / 2 - thickness / 2]))
        glass.addChild(pane(size: [length, height, thickness], position: [0, height / 2, -(width / 2 - thickness / 2)]))
        glass.addChild(pane(size: [thickness, height, width], position: [length / 2 - thickness / 2, height / 2, 0]))
        glass.addChild(pane(size: [thickness, height, width], position: [-(length / 2 - thickness / 2), height / 2, 0]))
        return glass
    }

    @MainActor
    private static func makeWater(length: Float, height: Float, width: Float, thickness: Float) -> Entity {
        let waterHeight = height - thickness * 2
        let water = ModelEntity(
            mesh: .generateBox(width: length - thickness * 2, height: waterHeight, depth: width - thickness * 2),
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
            mesh: .generateBox(width: length - thickness * 2, height: substrateHeight, depth: width - thickness * 2),
            materials: [substrateMaterial()]
        )
        substrate.name = "substrate"
        substrate.position = [0, thickness + substrateHeight / 2, 0]
        return substrate
    }

    @MainActor
    private static func makeMoss(thickness: Float) -> Entity {
        let moss = MossClump.starter
        let entity = ModelEntity(
            mesh: .generateSphere(radius: Float(TankLayout.meters(fromInches: moss.radius))),
            materials: [mossMaterial()]
        )
        entity.name = "moss"
        entity.scale = [1, Float(moss.height / moss.radius) * 0.45, 1]
        entity.position = [
            Float(TankLayout.meters(fromInches: moss.x)),
            thickness * 3 + Float(TankLayout.meters(fromInches: moss.height)) * 0.25,
            Float(TankLayout.meters(fromInches: moss.z)),
        ]
        return entity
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
    private static func mossMaterial() -> SimpleMaterial {
        SimpleMaterial(color: color(red: 0.22, green: 0.48, blue: 0.24, alpha: 1), isMetallic: false)
    }

    @MainActor
    private static func material(hex: String, translucency: Double) -> PhysicallyBasedMaterial {
        let rgb = rgb(hex)
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1))
        material.roughness = .init(floatLiteral: 0.85)
        material.metallic = .init(floatLiteral: 0)
        let opacity = Float(max(0.05, 1 - translucency))
        material.blending = .transparent(opacity: .init(floatLiteral: opacity))
        return material
    }

    private static func rgb(_ hex: String) -> (CGFloat, CGFloat, CGFloat) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        return (
            CGFloat((value >> 16) & 0xFF) / 255,
            CGFloat((value >> 8) & 0xFF) / 255,
            CGFloat(value & 0xFF) / 255
        )
    }

    private static func color(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) -> UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: alpha)
    }
}

@MainActor
private struct ShrimpMeshes {
    let sphere: MeshResource
    let cylinder: MeshResource
    let eyeMaterial: PhysicallyBasedMaterial

    init(look: ShrimpLook) {
        sphere = .generateSphere(radius: 0.5)
        cylinder = .generateCylinder(height: 0.02, radius: 0.01)
        var eye = PhysicallyBasedMaterial()
        eye.baseColor = .init(tint: UIColor(red: 0.05, green: 0.04, blue: 0.04, alpha: 1))
        eye.roughness = .init(floatLiteral: 0.4)
        eye.metallic = .init(floatLiteral: 0)
        eyeMaterial = eye
        _ = look
    }
}

struct CrawlComponent: Component {
    var colony: ShrimpColony
    var look: Creature
}
