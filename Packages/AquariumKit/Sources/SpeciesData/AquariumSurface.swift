import Foundation

public struct SurfaceVec3: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public static let zero = SurfaceVec3(x: 0, y: 0, z: 0)

    public var length: Double {
        (x * x + y * y + z * z).squareRoot()
    }

    public func normalized() -> SurfaceVec3 {
        let len = length
        guard len > 1e-12 else { return SurfaceVec3(x: 0, y: 1, z: 0) }
        return SurfaceVec3(x: x / len, y: y / len, z: z / len)
    }

    public static func + (lhs: SurfaceVec3, rhs: SurfaceVec3) -> SurfaceVec3 {
        SurfaceVec3(x: lhs.x + rhs.x, y: lhs.y + rhs.y, z: lhs.z + rhs.z)
    }

    public static func - (lhs: SurfaceVec3, rhs: SurfaceVec3) -> SurfaceVec3 {
        SurfaceVec3(x: lhs.x - rhs.x, y: lhs.y - rhs.y, z: lhs.z - rhs.z)
    }

    public static func * (lhs: SurfaceVec3, rhs: Double) -> SurfaceVec3 {
        SurfaceVec3(x: lhs.x * rhs, y: lhs.y * rhs, z: lhs.z * rhs)
    }

    public func dot(_ other: SurfaceVec3) -> Double {
        x * other.x + y * other.y + z * other.z
    }

    public func cross(_ other: SurfaceVec3) -> SurfaceVec3 {
        SurfaceVec3(
            x: y * other.z - z * other.y,
            y: z * other.x - x * other.z,
            z: x * other.y - y * other.x
        )
    }

    public func distance(to other: SurfaceVec3) -> Double {
        (self - other).length
    }
}

public enum GlassWall: String, Equatable, Sendable, CaseIterable {
    case front
    case back
    case left
    case right
}

public enum CrawlSurface: Equatable, Sendable {
    case substrate
    case moss
    case glass(GlassWall)

    public var isGlass: Bool {
        if case .glass = self { return true }
        return false
    }

    public var glassWall: GlassWall? {
        if case .glass(let wall) = self { return wall }
        return nil
    }
}

public struct MossClump: Equatable, Sendable {
    public var x: Double
    public var z: Double
    public var radius: Double
    public var height: Double

    public init(x: Double, z: Double, radius: Double, height: Double) {
        self.x = x
        self.z = z
        self.radius = radius
        self.height = height
    }

    public static let starter = MossClump(x: 4, z: 0, radius: 2.2, height: 0.77)

    public func radialDistance(x px: Double, z pz: Double) -> Double {
        let dx = px - x
        let dz = pz - z
        return (dx * dx + dz * dz).squareRoot()
    }

    public func contains(x px: Double, z pz: Double) -> Bool {
        radialDistance(x: px, z: pz) <= radius
    }

    public func domeHeight(x px: Double, z pz: Double) -> Double {
        let r = radialDistance(x: px, z: pz)
        guard r < radius, radius > 0 else { return 0 }
        let u2 = (r * r) / (radius * radius)
        let s = max(0, 1 - u2)
        return height * s * s
    }

    public func domeNormal(x px: Double, z pz: Double) -> SurfaceVec3 {
        let r = radialDistance(x: px, z: pz)
        guard r < radius, radius > 0, height > 0 else {
            return SurfaceVec3(x: 0, y: 1, z: 0)
        }
        let dx = px - x
        let dz = pz - z
        let u2 = (r * r) / (radius * radius)
        let s = max(0, 1 - u2)
        let dhdx = height * 2 * s * (-2 * dx / (radius * radius))
        let dhdz = height * 2 * s * (-2 * dz / (radius * radius))
        return SurfaceVec3(x: -dhdx, y: 1, z: -dhdz).normalized()
    }
}

public struct SurfaceSample: Equatable, Sendable {
    public var point: SurfaceVec3
    public var normal: SurfaceVec3
    public var surface: CrawlSurface
}

public struct AquariumSurface: Sendable {
    public var tank: Tank
    public var moss: MossClump?

    public init(tank: Tank, moss: MossClump?) {
        self.tank = tank
        self.moss = moss
    }

    public var glassThickness: Double { TankLayout.glassThicknessIn }

    public var gravelY: Double {
        glassThickness + glassThickness * 2
    }

    public var innerHalfLength: Double {
        tank.lengthIn / 2 - glassThickness
    }

    public var innerHalfWidth: Double {
        tank.widthIn / 2 - glassThickness
    }

    public var innerMinY: Double { glassThickness }

    public var innerMaxY: Double {
        tank.heightIn - glassThickness
    }

    public func floorHeight(x: Double, z: Double) -> Double {
        gravelY + (moss?.domeHeight(x: x, z: z) ?? 0)
    }

    public func floorNormal(x: Double, z: Double) -> SurfaceVec3 {
        guard let moss, moss.contains(x: x, z: z) else {
            return SurfaceVec3(x: 0, y: 1, z: 0)
        }
        return moss.domeNormal(x: x, z: z)
    }

    public func floorSurface(x: Double, z: Double) -> CrawlSurface {
        if let moss, moss.contains(x: x, z: z), moss.domeHeight(x: x, z: z) > 0.01 {
            return .moss
        }
        return .substrate
    }

    public func floorSample(x: Double, z: Double) -> SurfaceSample {
        SurfaceSample(
            point: SurfaceVec3(x: x, y: floorHeight(x: x, z: z), z: z),
            normal: floorNormal(x: x, z: z),
            surface: floorSurface(x: x, z: z)
        )
    }

    public func glassX(_ wall: GlassWall) -> Double {
        switch wall {
        case .right: return innerHalfLength
        case .left: return -innerHalfLength
        case .front, .back: return 0
        }
    }

    public func glassZ(_ wall: GlassWall) -> Double {
        switch wall {
        case .front: return innerHalfWidth
        case .back: return -innerHalfWidth
        case .left, .right: return 0
        }
    }

    public func glassNormal(_ wall: GlassWall) -> SurfaceVec3 {
        switch wall {
        case .right: return SurfaceVec3(x: -1, y: 0, z: 0)
        case .left: return SurfaceVec3(x: 1, y: 0, z: 0)
        case .front: return SurfaceVec3(x: 0, y: 0, z: -1)
        case .back: return SurfaceVec3(x: 0, y: 0, z: 1)
        }
    }

    public func glassSample(wall: GlassWall, along: Double, y: Double) -> SurfaceSample {
        let point: SurfaceVec3
        switch wall {
        case .right, .left:
            point = SurfaceVec3(x: glassX(wall), y: y, z: along)
        case .front, .back:
            point = SurfaceVec3(x: along, y: y, z: glassZ(wall))
        }
        return SurfaceSample(point: point, normal: glassNormal(wall), surface: .glass(wall))
    }

    public func nearestWall(x: Double, z: Double) -> (wall: GlassWall, distance: Double) {
        let candidates: [(GlassWall, Double)] = [
            (.right, innerHalfLength - x),
            (.left, x + innerHalfLength),
            (.front, innerHalfWidth - z),
            (.back, z + innerHalfWidth),
        ]
        return candidates.min(by: { $0.1 < $1.1 }).map { ($0.0, $0.1) } ?? (.right, 0)
    }

    public func distanceToWall(_ wall: GlassWall, x: Double, z: Double) -> Double {
        switch wall {
        case .right: return innerHalfLength - x
        case .left: return x + innerHalfLength
        case .front: return innerHalfWidth - z
        case .back: return z + innerHalfWidth
        }
    }

    public func alongWall(_ wall: GlassWall, x: Double, z: Double) -> Double {
        switch wall {
        case .left, .right: return z
        case .front, .back: return x
        }
    }

    public func feetDistance(to sample: SurfaceSample, from point: SurfaceVec3) -> Double {
        abs((point - sample.point).dot(sample.normal))
    }

    public func containsInner(_ point: SurfaceVec3, epsilon: Double = 0) -> Bool {
        abs(point.x) <= innerHalfLength + epsilon
            && abs(point.z) <= innerHalfWidth + epsilon
            && point.y >= innerMinY - epsilon
            && point.y <= innerMaxY + epsilon
    }

    public func penetration(_ point: SurfaceVec3) -> Double {
        let px = max(0, abs(point.x) - innerHalfLength)
        let pz = max(0, abs(point.z) - innerHalfWidth)
        let pyLow = max(0, innerMinY - point.y)
        let pyHigh = max(0, point.y - innerMaxY)
        return max(px, pz, pyLow, pyHigh)
    }
}
