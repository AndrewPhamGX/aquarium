import Foundation

public struct ShrimpQuat: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double
    public var w: Double

    public init(x: Double, y: Double, z: Double, w: Double) {
        self.x = x
        self.y = y
        self.z = z
        self.w = w
    }

    public static let identity = ShrimpQuat(x: 0, y: 0, z: 0, w: 1)

    public static func axisAngle(axis: SurfaceVec3, angle: Double) -> ShrimpQuat {
        let n = axis.normalized()
        let half = angle * 0.5
        let s = sin(half)
        return ShrimpQuat(x: n.x * s, y: n.y * s, z: n.z * s, w: cos(half)).normalized()
    }

    public func normalized() -> ShrimpQuat {
        let len = (x * x + y * y + z * z + w * w).squareRoot()
        guard len > 1e-12 else { return .identity }
        return ShrimpQuat(x: x / len, y: y / len, z: z / len, w: w / len)
    }

    public static func * (lhs: ShrimpQuat, rhs: ShrimpQuat) -> ShrimpQuat {
        ShrimpQuat(
            x: lhs.w * rhs.x + lhs.x * rhs.w + lhs.y * rhs.z - lhs.z * rhs.y,
            y: lhs.w * rhs.y - lhs.x * rhs.z + lhs.y * rhs.w + lhs.z * rhs.x,
            z: lhs.w * rhs.z + lhs.x * rhs.y - lhs.y * rhs.x + lhs.z * rhs.w,
            w: lhs.w * rhs.w - lhs.x * rhs.x - lhs.y * rhs.y - lhs.z * rhs.z
        )
    }

    public func rotate(_ v: SurfaceVec3) -> SurfaceVec3 {
        let q = normalized()
        let tx = 2 * (q.y * v.z - q.z * v.y)
        let ty = 2 * (q.z * v.x - q.x * v.z)
        let tz = 2 * (q.x * v.y - q.y * v.x)
        return SurfaceVec3(
            x: v.x + q.w * tx + (q.y * tz - q.z * ty),
            y: v.y + q.w * ty + (q.z * tx - q.x * tz),
            z: v.z + q.w * tz + (q.x * ty - q.y * tx)
        )
    }

    public static func slerp(_ a: ShrimpQuat, _ b: ShrimpQuat, t: Double) -> ShrimpQuat {
        var end = b
        var dot = a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w
        if dot < 0 {
            end = ShrimpQuat(x: -b.x, y: -b.y, z: -b.z, w: -b.w)
            dot = -dot
        }
        if dot > 0.9995 {
            return ShrimpQuat(
                x: a.x + (end.x - a.x) * t,
                y: a.y + (end.y - a.y) * t,
                z: a.z + (end.z - a.z) * t,
                w: a.w + (end.w - a.w) * t
            ).normalized()
        }
        let theta = acos(min(1, max(-1, dot)))
        let s = sin(theta)
        let wa = sin((1 - t) * theta) / s
        let wb = sin(t * theta) / s
        return ShrimpQuat(
            x: a.x * wa + end.x * wb,
            y: a.y * wa + end.y * wb,
            z: a.z * wa + end.z * wb,
            w: a.w * wa + end.w * wb
        ).normalized()
    }

    public static func frame(up: SurfaceVec3, forward: SurfaceVec3) -> ShrimpQuat {
        let y = up.normalized()
        var z = forward - y * forward.dot(y)
        if z.length < 1e-8 {
            z = abs(y.y) < 0.9 ? SurfaceVec3(x: 0, y: 1, z: 0) : SurfaceVec3(x: 0, y: 0, z: 1)
            z = z - y * z.dot(y)
        }
        z = z.normalized()
        let x = y.cross(z).normalized()
        let m00 = x.x, m01 = y.x, m02 = z.x
        let m10 = x.y, m11 = y.y, m12 = z.y
        let m20 = x.z, m21 = y.z, m22 = z.z
        let trace = m00 + m11 + m22
        if trace > 0 {
            let s = (trace + 1).squareRoot() * 2
            return ShrimpQuat(x: (m21 - m12) / s, y: (m02 - m20) / s, z: (m10 - m01) / s, w: 0.25 * s).normalized()
        }
        if m00 > m11, m00 > m22 {
            let s = (1 + m00 - m11 - m22).squareRoot() * 2
            return ShrimpQuat(x: 0.25 * s, y: (m01 + m10) / s, z: (m02 + m20) / s, w: (m21 - m12) / s).normalized()
        }
        if m11 > m22 {
            let s = (1 + m11 - m00 - m22).squareRoot() * 2
            return ShrimpQuat(x: (m01 + m10) / s, y: 0.25 * s, z: (m12 + m21) / s, w: (m02 - m20) / s).normalized()
        }
        let s = (1 + m22 - m00 - m11).squareRoot() * 2
        return ShrimpQuat(x: (m02 + m20) / s, y: (m12 + m21) / s, z: 0.25 * s, w: (m10 - m01) / s).normalized()
    }

    public func angle(to other: ShrimpQuat) -> Double {
        let dot = min(1, abs(x * other.x + y * other.y + z * other.z + w * other.w))
        return 2 * acos(dot)
    }
}

public enum ShrimpPrimitive: Equatable, Sendable {
    case ellipsoid(SurfaceVec3)
    case cylinder(radius: Double, length: Double)
    case ellipticalCylinder(radiusX: Double, radiusY: Double, length: Double)
}

public enum ShrimpPartRole: Equatable, Sendable {
    case body
    case fin
    case eye
    case pattern
}

public struct ShrimpPart: Equatable, Sendable {
    public var name: String
    public var center: SurfaceVec3
    public var rotation: ShrimpQuat
    public var primitive: ShrimpPrimitive
    public var role: ShrimpPartRole
    public var color: String?

    public init(
        name: String,
        center: SurfaceVec3,
        rotation: ShrimpQuat,
        primitive: ShrimpPrimitive,
        role: ShrimpPartRole,
        color: String? = nil
    ) {
        self.name = name
        self.center = center
        self.rotation = rotation
        self.primitive = primitive
        self.role = role
        self.color = color
    }

    public var radius: Double {
        switch primitive {
        case .ellipsoid(let radii):
            return max(radii.x, radii.y, radii.z)
        case .cylinder(let radius, let length):
            return max(radius, length * 0.5)
        case .ellipticalCylinder(let radiusX, let radiusY, let length):
            return max(radiusX, radiusY, length * 0.5)
        }
    }
}

public struct ShrimpBody: Equatable, Sendable {
    public var lengthIn: Double
    public var parts: [ShrimpPart]

    public init(lengthIn: Double, parts: [ShrimpPart]) {
        self.lengthIn = lengthIn
        self.parts = parts
    }

    public static func make(
        look: ShrimpLook,
        lengthIn: Double,
        antennaAngle: Double,
        tailCurl: Double
    ) -> ShrimpBody {
        let length = lengthIn
        let half = length * 0.5
        let belly = length * 0.10
        var parts: [ShrimpPart] = []

        let snoutRadius = SurfaceVec3(x: length * 0.03, y: length * 0.025, z: length * 0.04)
        parts.append(ShrimpPart(
            name: "rostrum",
            center: SurfaceVec3(x: 0, y: belly, z: half - snoutRadius.z),
            rotation: .identity,
            primitive: .ellipsoid(snoutRadius),
            role: .body
        ))
        parts.append(ShrimpPart(
            name: "carapace",
            center: SurfaceVec3(x: 0, y: belly + length * 0.04, z: length * 0.22),
            rotation: .identity,
            primitive: .ellipsoid(SurfaceVec3(x: length * 0.14, y: length * 0.12, z: length * 0.16)),
            role: .body
        ))
        for side: Double in [-1, 1] {
            parts.append(ShrimpPart(
                name: side < 0 ? "eye-left" : "eye-right",
                center: SurfaceVec3(x: side * length * 0.10, y: belly + length * 0.08, z: length * 0.32),
                rotation: .identity,
                primitive: .ellipsoid(SurfaceVec3(x: length * 0.035, y: length * 0.035, z: length * 0.035)),
                role: .eye
            ))
        }

        let segments = max(1, look.segmentCount)
        for segment in 0..<segments {
            let t = Double(segment) / Double(max(segments - 1, 1))
            let taper = 1 - t * 0.45
            let z = length * (0.12 - t * 0.46)
            let y = belly + length * 0.03 * sin(t * .pi)
            parts.append(ShrimpPart(
                name: "segment-\(segment)",
                center: SurfaceVec3(x: 0, y: max(y, length * 0.08 * taper), z: z),
                rotation: .identity,
                primitive: .ellipsoid(SurfaceVec3(x: length * 0.10 * taper, y: length * 0.08 * taper, z: length * 0.07)),
                role: .body
            ))
            for (patternIndex, pattern) in look.patterns.enumerated() where pattern.kind != .solid {
                if pattern.region == .front, segment > 1 { continue }
                if pattern.region == .rear, segment < segments / 2 { continue }
                if pattern.kind == .band {
                    parts.append(ShrimpPart(
                        name: "pattern-\(patternIndex)-band-\(segment)",
                        center: SurfaceVec3(x: 0, y: max(y, length * 0.08 * taper), z: z),
                        rotation: ShrimpQuat.axisAngle(axis: SurfaceVec3(x: 1, y: 0, z: 0), angle: .pi / 2),
                        primitive: .ellipticalCylinder(
                            radiusX: length * 0.10 * taper,
                            radiusY: length * 0.08 * taper,
                            length: length * 0.035
                        ),
                        role: .pattern,
                        color: pattern.color
                    ))
                    continue
                }
                for side: Double in [-1, 1] {
                    parts.append(ShrimpPart(
                        name: "pattern-\(patternIndex)-\(segment)-\(side < 0 ? "left" : "right")",
                        center: SurfaceVec3(x: side * (length * 0.10 * taper - length * 0.02), y: y, z: z),
                        rotation: .identity,
                        primitive: .ellipsoid(SurfaceVec3(x: length * 0.02, y: length * 0.02, z: length * 0.04)),
                        role: .pattern,
                        color: pattern.color
                    ))
                }
            }
        }

        let fanRadiusZ = length * look.tailFan * 0.10
        let curl = ShrimpQuat.axisAngle(axis: SurfaceVec3(x: 1, y: 0, z: 0), angle: tailCurl * 0.9)
        for paddle in 0..<5 {
            let spread = Double(paddle - 2) * look.tailFan * 0.16
            parts.append(ShrimpPart(
                name: "tail-fan-\(paddle)",
                center: SurfaceVec3(x: spread * length, y: belly, z: -half + fanRadiusZ),
                rotation: curl,
                primitive: .ellipsoid(SurfaceVec3(x: length * 0.025, y: length * 0.012, z: fanRadiusZ)),
                role: .fin
            ))
        }

        let antennaLength = length * look.antennaLength
        let antennaRadius = length * 0.015
        for side: Double in [-1, 1] {
            let splay = ShrimpMotion.standard.antennaSplayRadians * side
            let yaw = ShrimpQuat.axisAngle(axis: SurfaceVec3(x: 0, y: 1, z: 0), angle: splay + antennaAngle * side)
            let pitch = ShrimpQuat.axisAngle(axis: SurfaceVec3(x: 1, y: 0, z: 0), angle: .pi / 2 - 0.55)
            let rotation = yaw * pitch
            let root = SurfaceVec3(x: side * length * 0.04, y: belly + length * 0.06, z: length * 0.40)
            let direction = rotation.rotate(SurfaceVec3(x: 0, y: 1, z: 0))
            parts.append(ShrimpPart(
                name: side < 0 ? "antenna-left" : "antenna-right",
                center: root + direction * (antennaLength * 0.5),
                rotation: rotation,
                primitive: .cylinder(radius: antennaRadius, length: antennaLength),
                role: .fin
            ))
        }

        let legLength = belly
        for leg in 0..<6 {
            let side: Double = leg < 3 ? -1 : 1
            parts.append(ShrimpPart(
                name: "leg-\(leg)",
                center: SurfaceVec3(
                    x: side * length * 0.11,
                    y: legLength * 0.5,
                    z: length * (0.14 - Double(leg % 3) * 0.12)
                ),
                rotation: .identity,
                primitive: .cylinder(radius: length * 0.012, length: legLength),
                role: .fin
            ))
        }

        return ShrimpBody(lengthIn: length, parts: parts)
    }

    public func snoutTipZ() -> Double {
        parts.filter { $0.name == "rostrum" }.map { tipZ($0, sign: 1) }.max() ?? 0
    }

    public func tailTipZ() -> Double {
        parts.filter { $0.name.hasPrefix("tail-fan") }.map { tipZ($0, sign: -1) }.min() ?? 0
    }

    public func snoutToTailLength() -> Double {
        snoutTipZ() - tailTipZ()
    }

    public func worldPoints(feet: SurfaceVec3, orientation: ShrimpQuat) -> [SurfaceVec3] {
        let axes = [
            SurfaceVec3(x: 1, y: 0, z: 0), SurfaceVec3(x: -1, y: 0, z: 0),
            SurfaceVec3(x: 0, y: 1, z: 0), SurfaceVec3(x: 0, y: -1, z: 0),
            SurfaceVec3(x: 0, y: 0, z: 1), SurfaceVec3(x: 0, y: 0, z: -1),
        ]
        return parts.flatMap { part in
            axes.map { supportPoint(part: part, feet: feet, orientation: orientation, direction: $0) }
        }
    }

    public func supportPoint(
        part: ShrimpPart,
        feet: SurfaceVec3,
        orientation: ShrimpQuat,
        direction: SurfaceVec3
    ) -> SurfaceVec3 {
        let center = feet + orientation.rotate(part.center)
        let worldFromPart = orientation * part.rotation
        let localDirection = conjugate(worldFromPart).rotate(direction.normalized())
        let offset = localSupport(part, direction: localDirection)
        return center + worldFromPart.rotate(offset)
    }

    private func conjugate(_ q: ShrimpQuat) -> ShrimpQuat {
        ShrimpQuat(x: -q.x, y: -q.y, z: -q.z, w: q.w)
    }

    public func horizontalRadius() -> Double {
        var radius = 0.0
        let steps = 180
        for step in 0..<steps {
            let angle = Double(step) / Double(steps) * .pi * 2
            let direction = SurfaceVec3(x: cos(angle), y: 0, z: sin(angle))
            for part in parts {
                let point = supportPoint(part: part, feet: .zero, orientation: .identity, direction: direction)
                radius = max(radius, hypot(point.x, point.z))
            }
        }
        return radius + 0.002
    }

    public func floorDeficit(surface: AquariumSurface, feet: SurfaceVec3, orientation: ShrimpQuat) -> Double {
        clearancePoints(feet: feet, orientation: orientation).map { point in
            surface.floorHeight(x: point.x, z: point.z) - point.y
        }.max() ?? 0
    }

    public func clearsSurface(_ surface: AquariumSurface, feet: SurfaceVec3, orientation: ShrimpQuat) -> Bool {
        // 1e-6 is the clearsSurface tolerance, not a measured penetration.
        clearancePoints(feet: feet, orientation: orientation).allSatisfy { point in
            surface.penetration(point) <= 1e-6
                && point.y + 1e-6 >= surface.floorHeight(x: point.x, z: point.z)
        }
    }

    public func clearancePoints(feet: SurfaceVec3, orientation: ShrimpQuat) -> [SurfaceVec3] {
        var directions = [
            SurfaceVec3(x: 1, y: 0, z: 0), SurfaceVec3(x: -1, y: 0, z: 0),
            SurfaceVec3(x: 0, y: 1, z: 0), SurfaceVec3(x: 0, y: -1, z: 0),
            SurfaceVec3(x: 0, y: 0, z: 1), SurfaceVec3(x: 0, y: 0, z: -1),
        ]
        for step in 0..<12 {
            let angle = Double(step) / 12 * .pi * 2
            directions.append(SurfaceVec3(x: cos(angle), y: -1, z: sin(angle)).normalized())
        }
        return parts.flatMap { part in
            directions.map { supportPoint(part: part, feet: feet, orientation: orientation, direction: $0) }
        }
    }

    private func localSupport(_ part: ShrimpPart, direction: SurfaceVec3) -> SurfaceVec3 {
        switch part.primitive {
        case .ellipsoid(let radii):
            let scaled = SurfaceVec3(
                x: direction.x * radii.x,
                y: direction.y * radii.y,
                z: direction.z * radii.z
            )
            let length = scaled.length
            guard length > 1e-12 else { return .zero }
            return SurfaceVec3(
                x: scaled.x * radii.x / length,
                y: scaled.y * radii.y / length,
                z: scaled.z * radii.z / length
            )
        case .cylinder(let radius, let length):
            let radial = hypot(direction.x, direction.z)
            let y = direction.y >= 0 ? length * 0.5 : -length * 0.5
            guard radial > 1e-12 else { return SurfaceVec3(x: 0, y: y, z: 0) }
            return SurfaceVec3(x: direction.x / radial * radius, y: y, z: direction.z / radial * radius)
        case .ellipticalCylinder(let radiusX, let radiusY, let length):
            let y = direction.y >= 0 ? length * 0.5 : -length * 0.5
            let scaled = hypot(direction.x * radiusX, direction.z * radiusY)
            guard scaled > 1e-12 else { return SurfaceVec3(x: 0, y: y, z: 0) }
            return SurfaceVec3(
                x: direction.x * radiusX * radiusX / scaled,
                y: y,
                z: direction.z * radiusY * radiusY / scaled
            )
        }
    }

    public func lowestPoint(feet: SurfaceVec3, orientation: ShrimpQuat) -> Double {
        worldPoints(feet: feet, orientation: orientation).map(\.y).min() ?? feet.y
    }

    private func tipZ(_ part: ShrimpPart, sign: Double) -> Double {
        let local = SurfaceVec3(x: 0, y: 0, z: sign * extentAlongZ(part))
        return part.center.z + part.rotation.rotate(local).z
    }

    private func extentAlongZ(_ part: ShrimpPart) -> Double {
        switch part.primitive {
        case .ellipsoid(let radii):
            return radii.z
        case .cylinder(_, let length):
            return length * 0.5
        case .ellipticalCylinder(_, _, let length):
            return length * 0.5
        }
    }
}

public struct MossMeshData: Equatable, Sendable {
    public var positions: [SurfaceVec3]
    public var normals: [SurfaceVec3]
    public var indices: [UInt32]
}

extension AquariumSurface {
    public func mossMesh(rings: Int = 10, segments: Int = 20) -> MossMeshData? {
        guard let moss else { return nil }
        var positions: [SurfaceVec3] = []
        var normals: [SurfaceVec3] = []
        var indices: [UInt32] = []
        positions.append(SurfaceVec3(x: moss.x, y: floorHeight(x: moss.x, z: moss.z), z: moss.z))
        normals.append(moss.domeNormal(x: moss.x, z: moss.z))
        for ring in 1...rings {
            let u = Double(ring) / Double(rings)
            for segment in 0..<segments {
                let angle = Double(segment) / Double(segments) * .pi * 2
                let x = moss.x + cos(angle) * moss.radius * u
                let z = moss.z + sin(angle) * moss.radius * u
                positions.append(SurfaceVec3(x: x, y: floorHeight(x: x, z: z), z: z))
                normals.append(moss.domeNormal(x: x, z: z))
            }
        }
        for segment in 0..<segments {
            let next = (segment + 1) % segments
            indices.append(contentsOf: [0, UInt32(1 + next), UInt32(1 + segment)])
        }
        for ring in 1..<rings {
            for segment in 0..<segments {
                let next = (segment + 1) % segments
                let a = UInt32(1 + (ring - 1) * segments + segment)
                let b = UInt32(1 + (ring - 1) * segments + next)
                let c = UInt32(1 + ring * segments + segment)
                let d = UInt32(1 + ring * segments + next)
                indices.append(contentsOf: [a, b, c, b, d, c])
            }
        }
        return MossMeshData(positions: positions, normals: normals, indices: indices)
    }

    public static func faceNormal(_ mesh: MossMeshData, triangle: Int) -> SurfaceVec3 {
        let i = triangle * 3
        let a = mesh.positions[Int(mesh.indices[i])]
        let b = mesh.positions[Int(mesh.indices[i + 1])]
        let c = mesh.positions[Int(mesh.indices[i + 2])]
        return (b - a).cross(c - a).normalized()
    }
}
