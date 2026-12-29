import Foundation

public struct TankBoundsMeters: Equatable, Sendable {
    public var length: Double
    public var width: Double
    public var height: Double

    public init(length: Double, width: Double, height: Double) {
        self.length = length
        self.width = width
        self.height = height
    }
}

public enum TankLayout {
    public static let inchesToMeters = 0.0254
    public static let glassThicknessIn = 0.25

    public static func meters(fromInches inches: Double) -> Double {
        inches * inchesToMeters
    }

    public static func outerBoundsMeters(for tank: Tank) -> TankBoundsMeters {
        TankBoundsMeters(
            length: meters(fromInches: tank.lengthIn),
            width: meters(fromInches: tank.widthIn),
            height: meters(fromInches: tank.heightIn)
        )
    }
}

public struct FishPose: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double
    public var headingRadians: Double

    public init(x: Double, y: Double, z: Double, headingRadians: Double) {
        self.x = x
        self.y = y
        self.z = z
        self.headingRadians = headingRadians
    }
}

public enum FishSwimPath {
    public static let bodyWidthFactor = 0.28
    public static let bodyHeightFactor = 0.45

    public static func pose(at time: TimeInterval, tank: Tank, fishLengthIn: Double) -> FishPose {
        let bounds = swimCenterBounds(tank: tank, fishLengthIn: fishLengthIn)
        let period = 12.0
        let angle = (time / period) * 2 * Double.pi
        let x = bounds.centerX + bounds.radiusX * cos(angle)
        let z = bounds.centerZ + bounds.radiusZ * sin(angle)
        let y = bounds.centerY + bounds.radiusY * sin(angle * 2)
        let dx = -bounds.radiusX * sin(angle)
        let dz = bounds.radiusZ * cos(angle)
        let heading = atan2(dx, dz)
        return FishPose(x: x, y: y, z: z, headingRadians: heading)
    }

    public static func bodyFitsInsideGlass(pose: FishPose, tank: Tank, fishLengthIn: Double) -> Bool {
        let halfLength = fishLengthIn / 2
        let halfWidth = fishLengthIn * bodyWidthFactor / 2
        let halfHeight = fishLengthIn * bodyHeightFactor / 2
        let dirX = sin(pose.headingRadians)
        let dirZ = cos(pose.headingRadians)
        let extentX = abs(dirX) * halfLength + abs(dirZ) * halfWidth
        let extentZ = abs(dirZ) * halfLength + abs(dirX) * halfWidth
        let glass = TankLayout.glassThicknessIn
        let minX = -tank.lengthIn / 2 + glass
        let maxX = tank.lengthIn / 2 - glass
        let minZ = -tank.widthIn / 2 + glass
        let maxZ = tank.widthIn / 2 - glass
        let minY = glass
        let maxY = tank.heightIn - glass
        return pose.x - extentX >= minX
            && pose.x + extentX <= maxX
            && pose.z - extentZ >= minZ
            && pose.z + extentZ <= maxZ
            && pose.y - halfHeight >= minY
            && pose.y + halfHeight <= maxY
    }

    private static func swimCenterBounds(
        tank: Tank,
        fishLengthIn: Double
    ) -> (centerX: Double, centerZ: Double, centerY: Double, radiusX: Double, radiusZ: Double, radiusY: Double) {
        let glass = TankLayout.glassThicknessIn
        let halfLength = fishLengthIn / 2
        let halfWidth = fishLengthIn * bodyWidthFactor / 2
        let halfHeight = fishLengthIn * bodyHeightFactor / 2
        let margin = 0.15
        let maxExtent = max(halfLength, halfWidth) + margin
        let radiusX = max(0, tank.lengthIn / 2 - glass - maxExtent)
        let radiusZ = max(0, tank.widthIn / 2 - glass - maxExtent)
        let usableHeight = tank.heightIn - 2 * glass - 2 * halfHeight - 2 * margin
        let radiusY = max(0, usableHeight / 4)
        let centerY = tank.heightIn / 2
        return (0, 0, centerY, radiusX, radiusZ, radiusY)
    }
}
