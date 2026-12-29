public struct StockItem: Codable, Hashable, Sendable {
    public var speciesId: String
    public var count: Int

    public init(speciesId: String, count: Int) {
        self.speciesId = speciesId
        self.count = count
    }
}
