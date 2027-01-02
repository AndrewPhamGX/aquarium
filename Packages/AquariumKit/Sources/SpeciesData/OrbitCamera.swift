import Foundation

public struct OrbitCamera: Equatable, Sendable {
    public var yaw: Double
    public private(set) var userPitch: Double
    public var distance: Double
    public var target: SurfaceVec3

    public static let verticalFOVDegrees = 60.0
    public static let portraitAspect = 9.0 / 19.5
    public static let startProjectedWidth = 0.84
    public static let startProjectedHeight = 0.84
    public static let startPitch = 25.0 * .pi / 180
    public static let floorClearanceMeters = 0.02
    public static let nearPlaneMarginMeters = 0.08
    public static let maxPitch = Double.pi / 2 - 0.08

    public var pitch: Double {
        get { userPitch }
        set { userPitch = newValue }
    }

    public init(yaw: Double, pitch: Double, distance: Double, target: SurfaceVec3) {
        self.yaw = yaw
        self.userPitch = pitch
        self.distance = distance
        self.target = target
    }

    public func drawnPitch(for tank: Tank) -> Double {
        let minPitch = Self.minimumPitch(distance: distance, tank: tank)
        return min(max(userPitch, minPitch), Self.maxPitch)
    }

    public func position(for tank: Tank) -> SurfaceVec3 {
        position(pitch: drawnPitch(for: tank))
    }

    public var position: SurfaceVec3 {
        position(pitch: userPitch)
    }

    private func position(pitch: Double) -> SurfaceVec3 {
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
        StartDistanceCache.distance(for: tank) {
            max(fitDistance(for: tank, axis: .width), fitDistance(for: tank, axis: .height))
        }
    }

    private enum FitAxis {
        case width
        case height
    }

    private static func fitDistance(for tank: Tank, axis: FitAxis) -> Double {
        var low = 0.05
        var high = 8.0
        for _ in 0..<40 {
            let mid = (low + high) / 2
            let camera = OrbitCamera(yaw: 0, pitch: startPitch, distance: mid, target: lookTarget(for: tank))
            let projection = projectedFraction(camera: camera, tank: tank, aspect: portraitAspect)
            let fits: Bool
            switch axis {
            case .width:
                fits = projection.width <= startProjectedWidth && projection.minX >= -1 && projection.maxX <= 1
            case .height:
                fits = projection.height <= startProjectedHeight && projection.minY >= -1 && projection.maxY <= 1
            }
            if fits {
                high = mid
            } else {
                low = mid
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
        projectedFraction(camera: camera, tank: tank, aspect: aspect).width
    }

    public static func projectedHeightFraction(camera: OrbitCamera, tank: Tank) -> Double {
        projectedFraction(camera: camera, tank: tank, aspect: portraitAspect).height
    }

    private static func projectedFraction(camera: OrbitCamera, tank: Tank, aspect: Double) -> (width: Double, height: Double, minX: Double, maxX: Double, minY: Double, maxY: Double) {
        let bounds = TankLayout.outerBoundsMeters(for: tank)
        let corners = tankCorners(bounds)
        let eye = camera.position
        let forward = (camera.target - eye).normalized()
        let right = forward.cross(SurfaceVec3(x: 0, y: 1, z: 0)).normalized()
        let up = right.cross(forward)
        let halfWidth = tan(horizontalFOVRadians(aspect: aspect) / 2)
        let halfHeight = tan(verticalFOVDegrees * .pi / 360)
        var minX = Double.infinity
        var maxX = -Double.infinity
        var minY = Double.infinity
        var maxY = -Double.infinity
        var seen = false
        for corner in corners {
            let relative = corner - eye
            let depth = relative.dot(forward)
            guard depth > 1e-6 else { continue }
            seen = true
            let ndcX = relative.dot(right) / depth / halfWidth
            let ndcY = relative.dot(up) / depth / halfHeight
            minX = min(minX, ndcX)
            maxX = max(maxX, ndcX)
            minY = min(minY, ndcY)
            maxY = max(maxY, ndcY)
        }
        guard seen else { return (2, 2, -2, 2, -2, 2) }
        return ((maxX - minX) / 2, (maxY - minY) / 2, minX, maxX, minY, maxY)
    }

    private static func tankCorners(_ bounds: TankBoundsMeters) -> [SurfaceVec3] {
        [
            SurfaceVec3(x: -bounds.length / 2, y: 0, z: -bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: 0, z: -bounds.width / 2),
            SurfaceVec3(x: -bounds.length / 2, y: 0, z: bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: 0, z: bounds.width / 2),
            SurfaceVec3(x: -bounds.length / 2, y: bounds.height, z: -bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: bounds.height, z: -bounds.width / 2),
            SurfaceVec3(x: -bounds.length / 2, y: bounds.height, z: bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: bounds.height, z: bounds.width / 2),
        ]
    }

    public mutating func clamp(to tank: Tank) {
        distance = min(max(distance, Self.minimumDistance(for: tank)), Self.maximumDistance(for: tank))
        userPitch = min(max(userPitch, -Self.maxPitch), Self.maxPitch)
        yaw = yaw.remainder(dividingBy: .pi * 2)
        target = Self.lookTarget(for: tank)
    }

    public mutating func orbit(deltaYaw: Double, deltaPitch: Double, tank: Tank) {
        yaw += deltaYaw
        userPitch += deltaPitch
        clamp(to: tank)
    }

    public mutating func zoom(scale: Double, tank: Tank) {
        guard scale.isFinite, scale > 0 else { return }
        distance /= scale
        clamp(to: tank)
    }
}

private enum StartDistanceCache {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var values: [String: Double] = [:]

    static func distance(for tank: Tank, compute: () -> Double) -> Double {
        let key = "\(tank.lengthIn)x\(tank.widthIn)x\(tank.heightIn)"
        lock.lock()
        if let cached = values[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()
        let value = compute()
        lock.lock()
        values[key] = value
        lock.unlock()
        return value
    }
}
