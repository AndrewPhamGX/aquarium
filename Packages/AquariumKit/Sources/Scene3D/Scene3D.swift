import CoreGraphics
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
        let preview = TankPreview.make(
            tank: tank,
            creatures: creatures,
            seed: UInt64.random(in: UInt64.min...UInt64.max)
        )
        let surface = AquariumSurface(tank: tank, moss: preview.moss)
        root.addChild(makeMoss(surface: surface))

        // TODO: Give each shrimp its own simulation body so mixed stock can share a tank.
        let species = tank.stock.filter { $0.count > 0 }.map(\.speciesId)
        if Set(species).count > 1 {
            print("Scene3D draws only the first stocked species.")
        }
        let lead = preview.look
        let body = shrimpLook(lead)
        let colony = preview.colony
        let looks = Array(repeating: lead, count: preview.colonyCount)
        let meshes = ShrimpMeshes(look: body)
        var shrimpEntities: [Entity] = []
        var partEntities: [[String: Entity]] = []
        for index in colony.poses.indices {
            let made = makeShrimp(look: lead, meshes: meshes)
            made.entity.name = "\(shrimpName)-\(index)"
            apply(pose: colony.poses[index], to: made.entity, body: colony.body(for: colony.poses[index]), parts: made.parts)
            root.addChild(made.entity)
            shrimpEntities.append(made.entity)
            partEntities.append(made.parts)
        }
        root.components.set(CrawlComponent(colony: colony, looks: looks, shrimp: shrimpEntities, parts: partEntities))
        return root
    }

    @MainActor
    public static func shrimpEntityCount(in root: Entity) -> Int {
        root.children.filter { $0.name.hasPrefix("\(shrimpName)-") }.count
    }

    @MainActor
    public static func updateCrawling(in root: Entity, deltaTime: TimeInterval) {
        guard var crawl = root.components[CrawlComponent.self] else { return }
        crawl.colony.step(deltaTime: deltaTime)
        root.components.set(crawl)
        for (index, pose) in crawl.colony.poses.enumerated() where index < crawl.shrimp.count {
            apply(pose: pose, to: crawl.shrimp[index], body: crawl.colony.body(for: pose), parts: crawl.parts[index])
        }
    }

    @MainActor
    private static func apply(pose: ShrimpPose, to shrimp: Entity, body: ShrimpBody, parts: [String: Entity]) {
        shrimp.position = [
            Float(TankLayout.meters(fromInches: pose.x)),
            Float(TankLayout.meters(fromInches: pose.y)),
            Float(TankLayout.meters(fromInches: pose.z)),
        ]
        shrimp.orientation = quat(pose.orientation)
        for part in body.parts {
            guard let entity = parts[part.name] else { continue }
            entity.position = [
                Float(TankLayout.meters(fromInches: part.center.x)),
                Float(TankLayout.meters(fromInches: part.center.y)),
                Float(TankLayout.meters(fromInches: part.center.z)),
            ]
            entity.orientation = quat(part.rotation)
        }
    }

    @MainActor
    private static func makeShrimp(look: Creature, meshes: ShrimpMeshes) -> (entity: Entity, parts: [String: Entity]) {
        let shrimp = Entity()
        var parts: [String: Entity] = [:]
        let bodyLook = shrimpLook(look)
        let body = ShrimpBody.make(look: bodyLook, lengthIn: look.adultSizeIn, antennaAngle: 0, tailCurl: 0)
        for part in body.parts {
            let material: PhysicallyBasedMaterial
            switch part.role {
            case .eye:
                material = meshes.eyeMaterial
            case .fin:
                material = meshes.finMaterial
            case .pattern:
                material = meshes.patternMaterial(hex: part.color ?? bodyLook.baseColor, translucency: bodyLook.translucency)
            case .body:
                material = meshes.bodyMaterial
            }
            let entity: ModelEntity
            switch part.primitive {
            case .ellipsoid(let radii):
                entity = ModelEntity(mesh: meshes.sphere, materials: [material])
                entity.scale = [
                    Float(TankLayout.meters(fromInches: radii.x * 2)),
                    Float(TankLayout.meters(fromInches: radii.y * 2)),
                    Float(TankLayout.meters(fromInches: radii.z * 2)),
                ]
            case .cylinder(let radius, let length):
                entity = ModelEntity(mesh: meshes.cylinder, materials: [material])
                entity.scale = [
                    Float(TankLayout.meters(fromInches: radius) / 0.01),
                    Float(TankLayout.meters(fromInches: length) / 0.02),
                    Float(TankLayout.meters(fromInches: radius) / 0.01),
                ]
            case .ellipticalCylinder(let radiusX, let radiusY, let length):
                entity = ModelEntity(mesh: meshes.cylinder, materials: [material])
                entity.scale = [
                    Float(TankLayout.meters(fromInches: radiusX) / 0.01),
                    Float(TankLayout.meters(fromInches: length) / 0.02),
                    Float(TankLayout.meters(fromInches: radiusY) / 0.01),
                ]
            }
            entity.name = part.name
            entity.position = [
                Float(TankLayout.meters(fromInches: part.center.x)),
                Float(TankLayout.meters(fromInches: part.center.y)),
                Float(TankLayout.meters(fromInches: part.center.z)),
            ]
            entity.orientation = quat(part.rotation)
            shrimp.addChild(entity)
            parts[part.name] = entity
        }
        return (shrimp, parts)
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
        if let mesh = mossDomeMesh(surface: surface) {
            let entity = ModelEntity(mesh: mesh, materials: [mossMaterial()])
            entity.name = "moss"
            return entity
        }
        let entity = ModelEntity(
            mesh: .generateSphere(radius: Float(TankLayout.meters(fromInches: moss.radius))),
            materials: [mossMaterial()]
        )
        entity.name = "moss"
        entity.scale = [1, Float(moss.height / moss.radius), 1]
        entity.position = [
            Float(TankLayout.meters(fromInches: moss.x)),
            Float(TankLayout.meters(fromInches: surface.gravelY)),
            Float(TankLayout.meters(fromInches: moss.z)),
        ]
        return entity
    }

    private static func mossDomeMesh(surface: AquariumSurface) -> MeshResource? {
        guard let data = surface.mossMesh() else { return nil }
        var descriptor = MeshDescriptor(name: "moss-dome")
        descriptor.positions = MeshBuffers.Positions(data.positions.map {
            SIMD3<Float>(
                Float(TankLayout.meters(fromInches: $0.x)),
                Float(TankLayout.meters(fromInches: $0.y)),
                Float(TankLayout.meters(fromInches: $0.z))
            )
        })
        descriptor.normals = MeshBuffers.Normals(data.normals.map {
            SIMD3<Float>(Float($0.x), Float($0.y), Float($0.z))
        })
        descriptor.primitives = .triangles(data.indices)
        return try? MeshResource.generate(from: [descriptor])
    }

    private static func quat(_ value: ShrimpQuat) -> simd_quatf {
        simd_quatf(ix: Float(value.x), iy: Float(value.y), iz: Float(value.z), r: Float(value.w))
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
        var material = SimpleMaterial(
            color: color(red: 0.76, green: 0.68, blue: 0.45, alpha: 1),
            isMetallic: false
        )
        if let texture = gravelTexture() {
            material.color = .init(tint: .white, texture: .init(texture))
        }
        return material
    }

    private static func gravelTexture() -> TextureResource? {
        let size = 128
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        var rng = SplitMix64(seed: 0x6A7A_E11E)
        for y in 0..<size {
            for x in 0..<size {
                let pebble = rng.unit()
                let shade = 0.55 + pebble * 0.35
                let warm = rng.unit()
                let i = (y * size + x) * 4
                pixels[i] = UInt8(min(255, (0.62 + warm * 0.22) * shade * 255))
                pixels[i + 1] = UInt8(min(255, (0.52 + warm * 0.16) * shade * 255))
                pixels[i + 2] = UInt8(min(255, (0.32 + warm * 0.10) * shade * 255))
                pixels[i + 3] = 255
            }
        }
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData),
              let image = CGImage(
                width: size,
                height: size,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: size * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ) else {
            return nil
        }
        return try? TextureResource.generate(from: image, options: .init(semantic: .color))
    }

    @MainActor
    private static func mossMaterial() -> SimpleMaterial {
        SimpleMaterial(color: color(red: 0.22, green: 0.48, blue: 0.24, alpha: 1), isMetallic: false)
    }

    @MainActor
    fileprivate static func material(hex: String, translucency: Double) -> PhysicallyBasedMaterial {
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
    var looks: [Creature]
    var shrimp: [Entity]
    var parts: [[String: Entity]]
}
