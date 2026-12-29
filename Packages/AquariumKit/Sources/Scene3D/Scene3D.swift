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
        let surface = AquariumSurface(tank: tank, moss: .starter)
        if surface.moss != nil {
            root.addChild(makeMoss(surface: surface))
        }

        let creaturesByID = Dictionary(uniqueKeysWithValues: creatures.map { ($0.id, $0) })
        var colonyCount = 0
        var look = creatures.first ?? ShrimpLookCatalog.cherry
        for item in tank.stock {
            guard item.count > 0, let creature = creaturesByID[item.speciesId] else {
                continue
            }
            look = creature
            colonyCount += item.count
        }

        let body = shrimpLook(look)
        let colony = ShrimpColony(
            count: colonyCount,
            tank: tank,
            lengthIn: look.adultSizeIn,
            locomotion: look.locomotion,
            moss: surface.moss,
            seed: UInt64.random(in: UInt64.min...UInt64.max),
            spec: .from(look: body, lengthIn: look.adultSizeIn)
        )
        let meshes = ShrimpMeshes(look: body)
        var shrimpEntities: [Entity] = []
        for index in colony.poses.indices {
            let shrimp = makeShrimp(look: look, meshes: meshes)
            shrimp.name = "\(shrimpName)-\(index)"
            apply(pose: colony.poses[index], to: shrimp)
            root.addChild(shrimp)
            shrimpEntities.append(shrimp)
        }
        root.components.set(CrawlComponent(colony: colony, look: look, shrimp: shrimpEntities))
        return root
    }

    @MainActor
    public static func updateCrawling(in root: Entity, deltaTime: TimeInterval) {
        guard var crawl = root.components[CrawlComponent.self] else { return }
        crawl.colony.step(deltaTime: deltaTime)
        root.components.set(crawl)
        for (index, pose) in crawl.colony.poses.enumerated() where index < crawl.shrimp.count {
            apply(pose: pose, to: crawl.shrimp[index])
        }
    }

    @MainActor
    private static func apply(pose: ShrimpPose, to shrimp: Entity) {
        shrimp.position = [
            Float(TankLayout.meters(fromInches: pose.x)),
            Float(TankLayout.meters(fromInches: pose.y)),
            Float(TankLayout.meters(fromInches: pose.z)),
        ]
        shrimp.orientation = orientation(normal: pose.normal, heading: pose.heading)

        if let tail = shrimp.findEntity(named: "tail") {
            tail.orientation = simd_quatf(angle: Float(pose.tailCurl) * 0.9, axis: [1, 0, 0])
        }
        let splay = Float(ShrimpMotion.standard.antennaSplayRadians)
        for side: Float in [-1, 1] {
            if let antenna = shrimp.findEntity(named: side < 0 ? "antenna-left" : "antenna-right") {
                let base = simd_quatf(angle: side * splay, axis: [0, 1, 0])
                    * simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
                let twitch = simd_quatf(angle: Float(pose.antennaTwitch) * 0.18, axis: [0, 0, 1])
                antenna.orientation = base * twitch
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
        let bodyMaterial = meshes.bodyMaterial
        let finMaterial = meshes.finMaterial

        let head = ModelEntity(mesh: meshes.sphere, materials: [bodyMaterial])
        head.scale = [length * 0.28, length * 0.24, length * 0.28]
        head.position = [0, length * 0.16, length * 0.28]
        shrimp.addChild(head)

        let rostrum = ModelEntity(mesh: meshes.sphere, materials: [bodyMaterial])
        rostrum.scale = [length * 0.06, length * 0.05, length * 0.08]
        rostrum.position = [0, length * 0.10, length * 0.46]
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
            piece.scale = [length * 0.20 * taper, length * 0.16 * taper, length * 0.14]
            piece.position = [0, length * (0.12 + 0.04 * sin(t * .pi)), length * (0.16 - t * 0.52)]
            shrimp.addChild(piece)
            addPattern(bodyLook, segment: segment, length: length, piecePosition: piece.position, to: shrimp, meshes: meshes)
        }

        let tail = Entity()
        tail.name = "tail"
        tail.position = [0, length * 0.10, -length * 0.46]
        for paddle in 0..<5 {
            let fan = ModelEntity(mesh: meshes.sphere, materials: [finMaterial])
            let spread = Float(paddle - 2) * Float(bodyLook.tailFan) * 0.18
            fan.scale = [length * 0.05, length * 0.02, length * Float(bodyLook.tailFan) * 0.16]
            fan.position = [spread * length, 0, -length * 0.04]
            tail.addChild(fan)
        }
        shrimp.addChild(tail)

        for side: Float in [-1, 1] {
            let antenna = ModelEntity(mesh: meshes.cylinder, materials: [finMaterial])
            antenna.name = side < 0 ? "antenna-left" : "antenna-right"
            let antennaLength = length * Float(bodyLook.antennaLength)
            antenna.scale = [length * 0.015 / 0.01, antennaLength / 0.02, length * 0.015 / 0.01]
            antenna.position = [side * length * 0.04, length * 0.14, length * 0.42 + antennaLength * 0.35]
            antenna.orientation = simd_quatf(angle: side * Float(ShrimpMotion.standard.antennaSplayRadians), axis: [0, 1, 0])
                * simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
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
        piecePosition: SIMD3<Float>,
        to shrimp: Entity,
        meshes: ShrimpMeshes
    ) {
        for pattern in look.patterns {
            if pattern.region == .front, segment > 1 { continue }
            if pattern.region == .rear, segment < 3 { continue }
            if pattern.kind == .solid { continue }
            for side: Float in [-1, 1] {
                let mark = ModelEntity(
                    mesh: meshes.sphere,
                    materials: [meshes.patternMaterial(hex: pattern.color, translucency: look.translucency)]
                )
                switch pattern.kind {
                case .stripe:
                    mark.scale = [length * 0.03, length * 0.025, length * 0.10]
                    mark.position = piecePosition + [side * length * 0.10, length * 0.02, 0]
                case .spots:
                    mark.scale = SIMD3(repeating: length * 0.04)
                    mark.position = piecePosition + [side * length * 0.09, 0, length * 0.02]
                case .band:
                    mark.scale = [length * 0.04, length * 0.12, length * 0.04]
                    mark.position = piecePosition + [side * length * 0.10, 0, 0]
                case .solid:
                    continue
                }
                shrimp.addChild(mark)
            }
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
    private static func makeMoss(surface: AquariumSurface) -> Entity {
        let moss = surface.moss ?? .starter
        let entity = ModelEntity(
            mesh: mossMesh(surface: surface, moss: moss),
            materials: [mossMaterial()]
        )
        entity.name = "moss"
        return entity
    }

    private static func mossMesh(surface: AquariumSurface, moss: MossClump) -> MeshResource {
        var positions: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        let rings = 10
        let segments = 20
        let top = surface.floorHeight(x: moss.x, z: moss.z)
        positions.append([
            Float(TankLayout.meters(fromInches: moss.x)),
            Float(TankLayout.meters(fromInches: top)),
            Float(TankLayout.meters(fromInches: moss.z)),
        ])
        for ring in 1...rings {
            let u = Double(ring) / Double(rings)
            for segment in 0..<segments {
                let angle = Double(segment) / Double(segments) * .pi * 2
                let x = moss.x + cos(angle) * moss.radius * u
                let z = moss.z + sin(angle) * moss.radius * u
                positions.append([
                    Float(TankLayout.meters(fromInches: x)),
                    Float(TankLayout.meters(fromInches: surface.floorHeight(x: x, z: z))),
                    Float(TankLayout.meters(fromInches: z)),
                ])
            }
        }
        for segment in 0..<segments {
            let next = (segment + 1) % segments
            indices.append(contentsOf: [0, UInt32(1 + segment), UInt32(1 + next)])
        }
        for ring in 1..<rings {
            for segment in 0..<segments {
                let next = (segment + 1) % segments
                let a = UInt32(1 + (ring - 1) * segments + segment)
                let b = UInt32(1 + (ring - 1) * segments + next)
                let c = UInt32(1 + ring * segments + segment)
                let d = UInt32(1 + ring * segments + next)
                indices.append(contentsOf: [a, c, b, b, c, d])
            }
        }
        var descriptor = MeshDescriptor(name: "moss-dome")
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.primitives = .triangles(indices)
        return (try? MeshResource.generate(from: [descriptor]))
            ?? .generateSphere(radius: Float(TankLayout.meters(fromInches: moss.radius)))
    }

    private static func orientation(normal: SurfaceVec3, heading: SurfaceVec3) -> simd_quatf {
        let up = simd_normalize(SIMD3<Float>(Float(normal.x), Float(normal.y), Float(normal.z)))
        var forward = SIMD3<Float>(Float(heading.x), Float(heading.y), Float(heading.z))
        forward -= up * simd_dot(forward, up)
        if simd_length(forward) < 0.0001 {
            forward = SIMD3<Float>(0, 0, 1)
        }
        forward = simd_normalize(forward)
        let right = simd_normalize(simd_cross(up, forward))
        let matrix = simd_float3x3(columns: (right, up, forward))
        return simd_quatf(matrix)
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
        if translucency <= 0 {
            material.blending = .opaque
        } else {
            let opacity = Float(max(0.05, 1 - translucency))
            material.blending = .transparent(opacity: .init(floatLiteral: opacity))
        }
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
    let bodyMaterial: PhysicallyBasedMaterial
    let finMaterial: PhysicallyBasedMaterial

    init(look: ShrimpLook) {
        sphere = .generateSphere(radius: 0.5)
        cylinder = .generateCylinder(height: 0.02, radius: 0.01)
        var eye = PhysicallyBasedMaterial()
        eye.baseColor = .init(tint: UIColor(red: 0.05, green: 0.04, blue: 0.04, alpha: 1))
        eye.roughness = .init(floatLiteral: 0.4)
        eye.metallic = .init(floatLiteral: 0)
        eyeMaterial = eye
        bodyMaterial = Scene3D.material(hex: look.baseColor, translucency: look.translucency)
        finMaterial = Scene3D.material(hex: look.resolvedFinColor, translucency: min(1, look.translucency + 0.08))
    }

    func patternMaterial(hex: String, translucency: Double) -> PhysicallyBasedMaterial {
        Scene3D.material(hex: hex, translucency: translucency)
    }
}

struct CrawlComponent: Component {
    var colony: ShrimpColony
    var look: Creature
    var shrimp: [Entity]
}
