import Foundation

public enum TankError: Error, Equatable, Sendable {
    case invalidDimension
}

public struct Tank: Codable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var lengthIn: Double
    public var widthIn: Double
    public var heightIn: Double
    public var waterType: WaterType
    public var stock: [StockItem]
    public var decor: [DecorItem]

    public var gallons: Double { lengthIn * widthIn * heightIn / 231 }

    public var hasSingleSpeciesStock: Bool {
        Set(stock.filter { $0.count > 0 }.map(\.speciesId)).count <= 1
    }

    @discardableResult
    public mutating func addStock(_ item: StockItem) -> Bool {
        guard item.count > 0 else { return false }
        let existing = Set(stock.filter { $0.count > 0 }.map(\.speciesId))
        if let current = existing.first, current != item.speciesId {
            return false
        }
        if let index = stock.firstIndex(where: { $0.speciesId == item.speciesId }) {
            stock[index].count += item.count
        } else {
            stock.append(item)
        }
        return true
    }

    public init(
        id: UUID = UUID(),
        name: String,
        lengthIn: Double,
        widthIn: Double,
        heightIn: Double,
        waterType: WaterType,
        stock: [StockItem] = [],
        decor: [DecorItem] = []
    ) throws {
        try Self.validateDimensions(lengthIn: lengthIn, widthIn: widthIn, heightIn: heightIn)
        self.id = id
        self.name = name
        self.lengthIn = lengthIn
        self.widthIn = widthIn
        self.heightIn = heightIn
        self.waterType = waterType
        self.stock = stock
        self.decor = decor
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let lengthIn = try container.decode(Double.self, forKey: .lengthIn)
        let widthIn = try container.decode(Double.self, forKey: .widthIn)
        let heightIn = try container.decode(Double.self, forKey: .heightIn)
        try Self.validateDimensions(lengthIn: lengthIn, widthIn: widthIn, heightIn: heightIn)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.lengthIn = lengthIn
        self.widthIn = widthIn
        self.heightIn = heightIn
        self.waterType = try container.decode(WaterType.self, forKey: .waterType)
        self.stock = try container.decode([StockItem].self, forKey: .stock)
        self.decor = try container.decode([DecorItem].self, forKey: .decor)
    }

    public static func fiveGallon(
        stock: [StockItem] = []
    ) throws -> Tank {
        try Tank(
            name: "5 gal",
            lengthIn: 16,
            widthIn: 8,
            heightIn: 10,
            waterType: .freshwater,
            stock: stock
        )
    }

    public static func twentyGallonHigh(
        stock: [StockItem] = [StockItem(speciesId: SpeciesCatalog.cherryShrimpID, count: ShrimpLookCatalog.defaultColonyCount)]
    ) throws -> Tank {
        try Tank(
            name: "20 gal",
            lengthIn: 24,
            widthIn: 12,
            heightIn: 16,
            waterType: .freshwater,
            stock: stock
        )
    }

    private static func validateDimensions(lengthIn: Double, widthIn: Double, heightIn: Double) throws {
        let dimensions = [lengthIn, widthIn, heightIn]
        guard dimensions.allSatisfy({ $0.isFinite && $0 > 0 }) else {
            throw TankError.invalidDimension
        }
    }
}
