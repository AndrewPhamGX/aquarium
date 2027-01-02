import Foundation

public struct OrbitCamera: Equatable, Sendable {
    public var yaw: Double
    public var pitch: Double
    public var distance: Double
    public var target: SurfaceVec3

    public static let verticalFOVDegrees = 60.0
    public static let startFloorFill = 0.70
    public static let floorClearanceMeters = 0.02
    public static let nearPlaneMarginMeters = 0.08
    public static let maxPitch = Double.pi / 2 - 0.08

    public init(yaw: Double, pitch: Double, distance: Double, target: SurfaceVec3) {
        self.yaw = yaw
        self.pitch = pitch
        self.distance = distance
        self.target = target
    }

    public var position: SurfaceVec3 {
        let cosPitch = cos(pitch)
        return SurfaceVec3(
            x: target.x + distance * cosPitch * sin(yaw),
            y: target.y + distance * sin(pitch),
            z: target.z + distance * cosPitch * cos(yaw)
        )
    }

    public static func start(for tank: Tank) -> OrbitCamera {
        var camera = OrbitCamera(
            yaw: atan2(0.85, 1.05),
            pitch: 0.32,
            distance: startDistance(for: tank),
            target: lookTarget(for: tank)
        )
        camera.clamp(to: tank)
        return camera
    }

    public static func lookTarget(for tank: Tank) -> SurfaceVec3 {
        SurfaceVec3(
            x: 0,
            y: TankLayout.meters(fromInches: tank.heightIn) * 0.45,
            z: 0
        )
    }

    public static func startDistance(for tank: Tank) -> Double {
        let length = TankLayout.meters(fromInches: tank.lengthIn)
        let halfVFOV = verticalFOVDegrees * .pi / 360
        return (length / startFloorFill) / (2 * tan(halfVFOV))
    }

    public static func minimumDistance(for tank: Tank) -> Double {
        let bounds = TankLayout.outerBoundsMeters(for: tank)
        let radius = 0.5 * (bounds.length * bounds.length + bounds.width * bounds.width + bounds.height * bounds.height).squareRoot()
        return radius + nearPlaneMarginMeters
    }

    public static func maximumDistance(for tank: Tank) -> Double {
        max(startDistance(for: tank) * 2.4, minimumDistance(for: tank) + 0.5)
    }

    public static func floorYMeters(for tank: Tank) -> Double {
        TankLayout.meters(fromInches: AquariumSurface(tank: tank, moss: nil).gravelY)
    }

    public static func minimumPitch(distance: Double, tank: Tank) -> Double {
        let targetY = lookTarget(for: tank).y
        let minY = floorYMeters(for: tank) + floorClearanceMeters
        let sine = (minY - targetY) / max(distance, 1e-6)
        return asin(min(1, max(-1, sine)))
    }

    public static func floorFillFraction(for tank: Tank, camera: OrbitCamera) -> Double {
        let length = TankLayout.meters(fromInches: tank.lengthIn)
        let halfVFOV = verticalFOVDegrees * .pi / 360
        let visibleHeight = 2 * camera.distance * tan(halfVFOV)
        return length / max(visibleHeight, 1e-6)
    }

    public mutating func clamp(to tank: Tank) {
        distance = min(max(distance, Self.minimumDistance(for: tank)), Self.maximumDistance(for: tank))
        let minPitch = Self.minimumPitch(distance: distance, tank: tank)
        pitch = min(max(pitch, minPitch), Self.maxPitch)
        yaw = yaw.remainder(dividingBy: .pi * 2)
        target = Self.lookTarget(for: tank)
    }

    public mutating func orbit(deltaYaw: Double, deltaPitch: Double, tank: Tank) {
        yaw += deltaYaw
        pitch += deltaPitch
        clamp(to: tank)
    }

    public mutating func zoom(scale: Double, tank: Tank) {
        guard scale.isFinite, scale > 0 else { return }
        distance /= scale
        clamp(to: tank)
    }
}
