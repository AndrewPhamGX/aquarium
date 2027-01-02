import Foundation

/// Preview camera that orbits the centre of the gravel. Lengths are inches and angles are radians.
public struct OrbitCamera: Sendable {
    public static let verticalFieldOfViewDegrees = 60.0
    public static let pitchRange = (8 * Double.pi / 180)...(85 * Double.pi / 180)
    /// Wider than RealityKit's default 0.01 m near plane, so the near plane cannot cut into the glass.
    public static let glassClearanceIn = 1.0

    public let target: SurfaceVec3
    public private(set) var yaw = 0.0
    public private(set) var pitch = Double.pi / 4
    public private(set) var distance: Double

    private let tank: Tank

    public init(tank: Tank) {
        self.tank = tank
        target = SurfaceVec3(x: 0, y: AquariumSurface(tank: tank, moss: nil).gravelY, z: 0)
        // At this yaw and pitch, 0.95 tank widths puts the gravel over about 70% of the view.
        distance = tank.widthIn * 0.95
        clampDistance()
    }

    public var position: SurfaceVec3 {
        target + direction * distance
    }

    public mutating func orbit(yawBy yawDelta: Double, pitchBy pitchDelta: Double) {
        yaw = (yaw + yawDelta).remainder(dividingBy: 2 * .pi)
        pitch = min(max(pitch + pitchDelta, Self.pitchRange.lowerBound), Self.pitchRange.upperBound)
        clampDistance()
    }

    public mutating func zoom(by magnification: Double) {
        guard magnification > 0 else { return }
        distance /= magnification
        clampDistance()
    }

    private var direction: SurfaceVec3 {
        SurfaceVec3(x: cos(pitch) * sin(yaw), y: sin(pitch), z: cos(pitch) * cos(yaw))
    }

    private var maxDistance: Double {
        3 * max(tank.lengthIn, tank.widthIn, tank.heightIn)
    }

    /// Distance along the current direction to a box one clearance larger than the tank.
    /// A single radius would have to clear the top corners, which is too far for the start view.
    private var minDistance: Double {
        let ray = direction
        return min(
            (tank.lengthIn / 2 + Self.glassClearanceIn) / abs(ray.x),
            (tank.widthIn / 2 + Self.glassClearanceIn) / abs(ray.z),
            (tank.heightIn + Self.glassClearanceIn - target.y) / ray.y
        )
    }

    private mutating func clampDistance() {
        distance = max(minDistance, min(distance, maxDistance))
    }
}
