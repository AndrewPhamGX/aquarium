import Foundation

public struct FishLocalExtents: Equatable, Sendable {
    public var front: Double
    public var rear: Double
    public var halfWidth: Double
    public var halfHeight: Double

    public init(front: Double, rear: Double, halfWidth: Double, halfHeight: Double) {
        self.front = front
        self.rear = rear
        self.halfWidth = halfWidth
        self.halfHeight = halfHeight
    }
}

public enum PlaceholderFishGeometry {
    public static let bodyWidthFactor = 0.28
    public static let bodyHeightFactor = 0.45
    public static let bodyLengthFactor = 0.72
    public static let tailWidthFactor = 0.15
    public static let tailHeightFactor = 0.7
    public static let tailLengthFactor = 0.28
    public static let tailOffsetFactor = 0.42
    public static let tailWagRadians = 0.45
    public static let eyeRadiusFactor = 0.04
    public static let eyeOffsetXFactor = 0.28
    public static let eyeOffsetYFactor = 0.12
    public static let eyeOffsetZFactor = 0.22

    public static func localExtents(fishLengthIn: Double) -> FishLocalExtents {
        let length = fishLengthIn
        let width = length * bodyWidthFactor
        let height = length * bodyHeightFactor

        var front = length * bodyLengthFactor / 2
        var rear = length * bodyLengthFactor / 2
        var halfWidth = width / 2
        var halfHeight = height / 2

        let tailHalfWidth = width * tailWidthFactor / 2
        let tailHalfHeight = height * tailHeightFactor / 2
        let tailHalfLength = length * tailLengthFactor / 2
        let tailCenterZ = -length * tailOffsetFactor
        for wag in [-tailWagRadians, 0, tailWagRadians] {
            for xSign in [-1.0, 1.0] {
                for zSign in [-1.0, 1.0] {
                    let localX = xSign * tailHalfWidth
                    let localZ = tailCenterZ + zSign * tailHalfLength
                    let rotatedX = localX * cos(wag) + localZ * sin(wag)
                    let rotatedZ = -localX * sin(wag) + localZ * cos(wag)
                    front = max(front, rotatedZ)
                    rear = max(rear, -rotatedZ)
                    halfWidth = max(halfWidth, abs(rotatedX))
                    halfHeight = max(halfHeight, tailHalfHeight)
                }
            }
        }

        let eyeRadius = length * eyeRadiusFactor
        let eyeX = width * eyeOffsetXFactor
        let eyeY = height * eyeOffsetYFactor
        let eyeZ = length * eyeOffsetZFactor
        front = max(front, eyeZ + eyeRadius)
        rear = max(rear, -(eyeZ - eyeRadius))
        halfWidth = max(halfWidth, eyeX + eyeRadius)
        halfHeight = max(halfHeight, eyeY + eyeRadius)

        return FishLocalExtents(front: front, rear: rear, halfWidth: halfWidth, halfHeight: halfHeight)
    }
}
