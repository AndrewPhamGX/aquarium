import Foundation

public struct DecorItem: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var assetId: String
    public var x: Double
    public var y: Double
    public var z: Double
    public var rotationY: Double

    public init(
        id: UUID = UUID(),
        assetId: String,
        x: Double,
        y: Double,
        z: Double,
        rotationY: Double
    ) {
        self.id = id
        self.assetId = assetId
        self.x = x
        self.y = y
        self.z = z
        self.rotationY = rotationY
    }
}
