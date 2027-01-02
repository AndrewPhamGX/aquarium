import Foundation

public struct OrbitCamera: Equatable, Sendable {
    public var yaw: Double
    public var pitch: Double
    public var distance: Double
    public var target: SurfaceVec3

    public static let verticalFOVDegrees = 60.0
    public static let portraitAspect = 9.0 / 19.5
    public static let startProjectedWidth = 0.84
    public static let startPitch = 25.0 * .pi / 180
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
            yaw: 0,
            pitch: startPitch,
            distance: unclampedStartDistance(for: tank),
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

    public static func horizontalFOVRadians(aspect: Double = portraitAspect) -> Double {
        2 * atan(tan(verticalFOVDegrees * .pi / 360) * aspect)
    }

    public static func unclampedStartDistance(for tank: Tank) -> Double {
        var low = 0.05
        var high = 8.0
        for _ in 0..<40 {
            let mid = (low + high) / 2
            let camera = OrbitCamera(yaw: 0, pitch: startPitch, distance: mid, target: lookTarget(for: tank))
            if projectedWidthFraction(camera: camera, tank: tank, aspect: portraitAspect) > startProjectedWidth {
                low = mid
            } else {
                high = mid
            }
        }
        return (low + high) / 2
    }

    public static func minimumDistance(for tank: Tank) -> Double {
        let bounds = TankLayout.outerBoundsMeters(for: tank)
        let radius = 0.5 * (bounds.length * bounds.length + bounds.width * bounds.width + bounds.height * bounds.height).squareRoot()
        return radius + nearPlaneMarginMeters
    }

    public static func maximumDistance(for tank: Tank) -> Double {
        max(unclampedStartDistance(for: tank) * 2.4, minimumDistance(for: tank) + 0.5)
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

    public static func projectedWidthFraction(camera: OrbitCamera, tank: Tank, aspect: Double) -> Double {
        let bounds = TankLayout.outerBoundsMeters(for: tank)
        let corners = [
            SurfaceVec3(x: -bounds.length / 2, y: 0, z: -bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: 0, z: -bounds.width / 2),
            SurfaceVec3(x: -bounds.length / 2, y: 0, z: bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: 0, z: bounds.width / 2),
            SurfaceVec3(x: -bounds.length / 2, y: bounds.height, z: -bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: bounds.height, z: -bounds.width / 2),
            SurfaceVec3(x: -bounds.length / 2, y: bounds.height, z: bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: bounds.height, z: bounds.width / 2),
        ]
        let eye = camera.position
        let forward = (camera.target - eye).normalized()
        let right = forward.cross(SurfaceVec3(x: 0, y: 1, z: 0)).normalized()
        let halfWidth = tan(horizontalFOVRadians(aspect: aspect) / 2)
        var minX = Double.infinity
        var maxX = -Double.infinity
        for corner in corners {
            let relative = corner - eye
            let depth = relative.dot(forward)
            guard depth > 1e-6 else { continue }
            let ndcX = relative.dot(right) / depth / halfWidth
            minX = min(minX, ndcX)
            maxX = max(maxX, ndcX)
        }
        return (maxX - minX) / 2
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
