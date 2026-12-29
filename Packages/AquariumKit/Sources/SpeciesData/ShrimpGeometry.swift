import Foundation

public struct ShrimpBodySpec: Equatable, Sendable {
    public var lengthIn: Double
    public var antennaLength: Double
    public var tailFan: Double
    public var segmentCount: Int

    public init(lengthIn: Double, antennaLength: Double, tailFan: Double, segmentCount: Int = 6) {
        self.lengthIn = lengthIn
        self.antennaLength = antennaLength
        self.tailFan = tailFan
        self.segmentCount = segmentCount
    }

    public static let cherry = ShrimpBodySpec(
        lengthIn: 1.25,
        antennaLength: 0.80,
        tailFan: 0.28,
        segmentCount: 6
    )

    public static func from(look: ShrimpLook, lengthIn: Double) -> ShrimpBodySpec {
        ShrimpBodySpec(
            lengthIn: lengthIn,
            antennaLength: look.antennaLength,
            tailFan: look.tailFan,
            segmentCount: look.segmentCount
        )
    }
}

public struct ShrimpLocalPart: Equatable, Sendable {
    public var name: String
    public var point: SurfaceVec3
    public var radius: Double

    public init(name: String, point: SurfaceVec3, radius: Double) {
        self.name = name
        self.point = point
        self.radius = radius
    }
}

public enum ShrimpGeometry {
    public static let snoutName = "snout"
    public static let tailName = "tail-tip"

    public static func localParts(spec: ShrimpBodySpec, antennaSplay: Double = ShrimpMotion.standard.antennaSplayRadians) -> [ShrimpLocalPart] {
        let length = spec.lengthIn
        let half = length * 0.5
        let snoutRadius = length * 0.03
        let tailRadius = length * 0.03
        var parts: [ShrimpLocalPart] = [
            ShrimpLocalPart(name: snoutName, point: SurfaceVec3(x: 0, y: length * 0.10, z: half), radius: 0),
            ShrimpLocalPart(
                name: "rostrum",
                point: SurfaceVec3(x: 0, y: max(length * 0.08, length * 0.04), z: half - length * 0.04),
                radius: length * 0.04
            ),
            ShrimpLocalPart(
                name: "head",
                point: SurfaceVec3(x: 0, y: length * 0.16, z: length * 0.28),
                radius: length * 0.14
            ),
            ShrimpLocalPart(name: tailName, point: SurfaceVec3(x: 0, y: length * 0.10, z: -half), radius: 0),
        ]
        _ = snoutRadius
        _ = tailRadius

        let segments = max(1, spec.segmentCount)
        for segment in 0..<segments {
            let t = Double(segment) / Double(segments)
            let z = length * (0.16 - t * 0.52)
            let y = length * (0.12 + 0.04 * sin(t * .pi))
            let taper = 1 - t * 0.45
            let radius = length * 0.10 * taper
            parts.append(
                ShrimpLocalPart(
                    name: "segment-\(segment)",
                    point: SurfaceVec3(x: 0, y: max(y, radius), z: z),
                    radius: radius
                )
            )
            parts.append(
                ShrimpLocalPart(
                    name: "mark-left-\(segment)",
                    point: SurfaceVec3(x: -length * 0.10, y: y, z: z),
                    radius: length * 0.03
                )
            )
            parts.append(
                ShrimpLocalPart(
                    name: "mark-right-\(segment)",
                    point: SurfaceVec3(x: length * 0.10, y: y, z: z),
                    radius: length * 0.03
                )
            )
        }

        for paddle in 0..<5 {
            let spread = Double(paddle - 2) * spec.tailFan * 0.18
            parts.append(
                ShrimpLocalPart(
                    name: "tail-fan-\(paddle)",
                    point: SurfaceVec3(x: spread * length, y: length * 0.06, z: -half + length * 0.02),
                    radius: length * spec.tailFan * 0.08
                )
            )
        }

        let antennaLength = length * spec.antennaLength
        for side: Double in [-1, 1] {
            let dir = antennaDirection(side: side, splay: antennaSplay)
            let root = SurfaceVec3(x: side * length * 0.04, y: length * 0.14, z: length * 0.42)
            parts.append(ShrimpLocalPart(name: side < 0 ? "antenna-left-root" : "antenna-right-root", point: root, radius: length * 0.015))
            parts.append(
                ShrimpLocalPart(
                    name: side < 0 ? "antenna-left-tip" : "antenna-right-tip",
                    point: root + dir * antennaLength,
                    radius: length * 0.015
                )
            )
        }

        for leg in 0..<6 {
            let side: Double = leg < 3 ? -1 : 1
            let radius = length * 0.02
            parts.append(
                ShrimpLocalPart(
                    name: "leg-\(leg)",
                    point: SurfaceVec3(
                        x: side * length * 0.12,
                        y: radius,
                        z: length * (0.16 - Double(leg % 3) * 0.12)
                    ),
                    radius: radius
                )
            )
        }

        parts.append(ShrimpLocalPart(name: "eye-left", point: SurfaceVec3(x: -length * 0.10, y: length * 0.16, z: length * 0.34), radius: length * 0.035))
        parts.append(ShrimpLocalPart(name: "eye-right", point: SurfaceVec3(x: length * 0.10, y: length * 0.16, z: length * 0.34), radius: length * 0.035))
        return parts.map { part in
            var raised = part
            if raised.point.y < raised.radius {
                raised.point.y = raised.radius
            }
            return raised
        }
    }

    public static func snoutToTailLength(spec: ShrimpBodySpec) -> Double {
        let parts = localParts(spec: spec)
        guard
            let snout = parts.first(where: { $0.name == snoutName }),
            let tail = parts.first(where: { $0.name == tailName })
        else {
            return 0
        }
        return snout.point.distance(to: tail.point)
    }

    public static func antennaDirection(side: Double, splay: Double) -> SurfaceVec3 {
        SurfaceVec3(x: sin(splay) * side, y: 0.12, z: cos(splay)).normalized()
    }

    public static func worldPoint(
        local: SurfaceVec3,
        feet: SurfaceVec3,
        normal: SurfaceVec3,
        heading: SurfaceVec3
    ) -> SurfaceVec3 {
        let up = normal.normalized()
        var forward = heading - up * heading.dot(up)
        if forward.length < 1e-8 {
            forward = abs(up.y) < 0.9 ? SurfaceVec3(x: 0, y: 1, z: 0) : SurfaceVec3(x: 0, y: 0, z: 1)
            forward = forward - up * forward.dot(up)
        }
        forward = forward.normalized()
        let right = up.cross(forward).normalized()
        return feet + right * local.x + up * local.y + forward * local.z
    }

    public static func worldParts(
        spec: ShrimpBodySpec,
        feet: SurfaceVec3,
        normal: SurfaceVec3,
        heading: SurfaceVec3
    ) -> [SurfaceVec3] {
        let upNormal = normal.normalized()
        let glass = abs(upNormal.y) < 0.5
        let wallHorizontal = SurfaceVec3(x: 0, y: 1, z: 0).cross(upNormal).normalized()
        return localParts(spec: spec).flatMap { part -> [SurfaceVec3] in
            var center = worldPoint(local: part.point, feet: feet, normal: normal, heading: heading)
            if glass, part.name.contains("antenna"), part.name.contains("tip") {
                let side: Double = part.name.contains("left") ? -1 : 1
                let antennaLength = spec.lengthIn * spec.antennaLength
                let splay = ShrimpMotion.standard.antennaSplayRadians
                let root = worldPoint(
                    local: SurfaceVec3(x: side * spec.lengthIn * 0.04, y: spec.lengthIn * 0.14, z: spec.lengthIn * 0.42),
                    feet: feet,
                    normal: normal,
                    heading: heading
                )
                center = root
                    + wallHorizontal * (side * sin(splay) * antennaLength)
                    + SurfaceVec3(x: 0, y: 1, z: 0) * (cos(splay) * antennaLength * 0.35)
                    + upNormal * (cos(splay) * antennaLength * 0.15)
            }
            let up = normal.normalized()
            var forward = heading - up * heading.dot(up)
            if forward.length < 1e-8 {
                forward = SurfaceVec3(x: 0, y: 0, z: 1)
            }
            forward = forward.normalized()
            let right = up.cross(forward).normalized()
            return [
                center,
                center + right * part.radius,
                center - right * part.radius,
                center + up * part.radius,
                center - up * part.radius,
                center + forward * part.radius,
                center - forward * part.radius,
            ]
        }
    }
}
