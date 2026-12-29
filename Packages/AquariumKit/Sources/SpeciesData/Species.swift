public struct Species: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var commonName: String
    public var adultLengthIn: Double

    public var adultLengthLabel: String {
        String(format: "%.1f in adult length", adultLengthIn)
    }

    public init(id: String, commonName: String, adultLengthIn: Double) {
        self.id = id
        self.commonName = commonName
        self.adultLengthIn = adultLengthIn
    }
}
