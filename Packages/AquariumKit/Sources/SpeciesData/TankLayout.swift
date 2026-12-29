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
