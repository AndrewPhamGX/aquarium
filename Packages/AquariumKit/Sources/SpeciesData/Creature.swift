import Foundation

public enum CreatureKind: String, Codable, Sendable {
    case fish
    case shrimp
    case snail
}

public enum Locomotion: String, Codable, Sendable {
    case swim
    case crawl
}

public enum PatternKind: String, Codable, Sendable {
    case stripe
    case spots
    case band
    case solid
}

public enum PatternRegion: String, Codable, Sendable {
    case full
    case front
    case rear
    case lateralLine
    case fins
}

public struct Pattern: Codable, Equatable, Sendable {
    public var kind: PatternKind
    public var region: PatternRegion
    public var color: String

    public init(kind: PatternKind, region: PatternRegion, color: String) {
        self.kind = kind
        self.region = region
        self.color = color
    }
}

public struct FishLook: Codable, Equatable, Sendable {
    public var lengthIn: Double?

    public init(lengthIn: Double?) {
        self.lengthIn = lengthIn
    }
}

public struct ShrimpLook: Codable, Equatable, Sendable {
    public var lengthIn: Double?
    public var baseColor: String
    public var finColor: String?
    public var patterns: [Pattern]
    public var segmentCount: Int
    public var tailFan: Double
    public var antennaLength: Double
    public var translucency: Double

    public init(
        lengthIn: Double?,
        baseColor: String,
        finColor: String?,
        patterns: [Pattern],
        segmentCount: Int,
        tailFan: Double,
        antennaLength: Double,
        translucency: Double
    ) {
        self.lengthIn = lengthIn
        self.baseColor = baseColor
        self.finColor = finColor
        self.patterns = patterns
        self.segmentCount = segmentCount
        self.tailFan = tailFan
        self.antennaLength = antennaLength
        self.translucency = translucency
    }

    public var resolvedFinColor: String { finColor ?? baseColor }
}

public enum Appearance: Equatable, Sendable {
    case fish(FishLook)
    case shrimp(ShrimpLook)

    public var lengthIn: Double? {
        switch self {
        case .fish(let look):
            return look.lengthIn
        case .shrimp(let look):
            return look.lengthIn
        }
    }
}

extension Appearance: Codable {
    private enum CodingKeys: String, CodingKey {
        case fish
        case shrimp
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fish = try container.decodeIfPresent(FishLook.self, forKey: .fish)
        let shrimp = try container.decodeIfPresent(ShrimpLook.self, forKey: .shrimp)
        switch (fish, shrimp) {
        case (.some(let look), .none):
            self = .fish(look)
        case (.none, .some(let look)):
            self = .shrimp(look)
        default:
            throw CreatureError.appearanceMustContainOneLook
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .fish(let look):
            try container.encode(look, forKey: .fish)
        case .shrimp(let look):
            try container.encode(look, forKey: .shrimp)
        }
    }
}

public enum CreatureError: Error, Equatable, Sendable {
    case appearanceMustContainOneLook
    case appearanceDoesNotMatchKind
    case adultSizeDoesNotMatchLook
    case waterRangeMinGreaterThanMax
    case scientificNameNeedsGenusAndSpecies
}

public enum ShrimpGenus: String, Codable, Sendable {
    case neocaridina
    case caridina
}

public struct OptionalRange: Codable, Equatable, Sendable {
    public var min: Double?
    public var max: Double?

    public init(min: Double? = nil, max: Double? = nil) throws {
        self.min = min
        self.max = max
        try validate()
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        min = try container.decodeIfPresent(Double.self, forKey: .min)
        max = try container.decodeIfPresent(Double.self, forKey: .max)
        try validate()
    }

    public func validate() throws {
        if let min, let max, min > max {
            throw CreatureError.waterRangeMinGreaterThanMax
        }
    }
}

public struct WaterRanges: Codable, Equatable, Sendable {
    public var tempC: OptionalRange?
    public var pH: OptionalRange?
    public var ghDegrees: OptionalRange?
    public var khDegrees: OptionalRange?
    public var tdsPpm: OptionalRange?

    public init(
        tempC: OptionalRange? = nil,
        pH: OptionalRange? = nil,
        ghDegrees: OptionalRange? = nil,
        khDegrees: OptionalRange? = nil,
        tdsPpm: OptionalRange? = nil
    ) throws {
        self.tempC = tempC
        self.pH = pH
        self.ghDegrees = ghDegrees
        self.khDegrees = khDegrees
        self.tdsPpm = tdsPpm
        try validate()
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        tempC = try container.decodeIfPresent(OptionalRange.self, forKey: .tempC)
        pH = try container.decodeIfPresent(OptionalRange.self, forKey: .pH)
        ghDegrees = try container.decodeIfPresent(OptionalRange.self, forKey: .ghDegrees)
        khDegrees = try container.decodeIfPresent(OptionalRange.self, forKey: .khDegrees)
        tdsPpm = try container.decodeIfPresent(OptionalRange.self, forKey: .tdsPpm)
        try validate()
    }

    public func validate() throws {
        try tempC?.validate()
        try pH?.validate()
        try ghDegrees?.validate()
        try khDegrees?.validate()
        try tdsPpm?.validate()
    }

    private enum CodingKeys: String, CodingKey {
        case tempC
        case pH
        case ghDegrees
        case khDegrees
        case tdsPpm
    }
}

public struct Source: Codable, Equatable, Sendable {
    public var title: String
    public var url: String
    public var license: String

    public init(title: String, url: String, license: String) {
        self.title = title
        self.url = url
        self.license = license
    }
}

public enum SpeciesValueFormat {
    public static let unknown = "Unknown"

    public static func text(_ value: String?) -> String {
        guard let value, !value.isEmpty else { return unknown }
        return value
    }

    public static func text(_ value: Double?) -> String {
        guard let value else { return unknown }
        if value.isFinite, value.rounded() == value, let integer = Int(exactly: value) {
            return String(integer)
        }
        return String(value)
    }

    public static func text(_ range: OptionalRange?) -> String {
        guard let range else { return unknown }
        switch (range.min, range.max) {
        case (nil, nil):
            return unknown
        case (let min?, nil):
            return "≥ \(text(min))"
        case (nil, let max?):
            return "≤ \(text(max))"
        case (let min?, let max?) where min == max:
            return text(min)
        case (let min?, let max?):
            return "\(text(min))–\(text(max))"
        }
    }
}

public struct Creature: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var commonName: String
    public var scientificName: String
    public var interbreedGroup: String?
    public var kind: CreatureKind
    public var locomotion: Locomotion
    public var adultSizeIn: Double
    public var appearance: Appearance
    public var water: WaterRanges
    public var sources: [Source]
    public var valuesArePlaceholders: Bool

    public init(
        id: String,
        commonName: String,
        scientificName: String,
        interbreedGroup: String?,
        kind: CreatureKind,
        locomotion: Locomotion,
        adultSizeIn: Double,
        appearance: Appearance,
        water: WaterRanges,
        sources: [Source],
        valuesArePlaceholders: Bool
    ) throws {
        self.id = id
        self.commonName = commonName
        self.scientificName = scientificName
        self.interbreedGroup = interbreedGroup
        self.kind = kind
        self.locomotion = locomotion
        self.adultSizeIn = adultSizeIn
        self.appearance = appearance
        self.water = water
        self.sources = sources
        self.valuesArePlaceholders = valuesArePlaceholders
        try validate()
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        commonName = try container.decode(String.self, forKey: .commonName)
        scientificName = try container.decode(String.self, forKey: .scientificName)
        interbreedGroup = try container.decodeIfPresent(String.self, forKey: .interbreedGroup)
        kind = try container.decode(CreatureKind.self, forKey: .kind)
        locomotion = try container.decode(Locomotion.self, forKey: .locomotion)
        adultSizeIn = try container.decode(Double.self, forKey: .adultSizeIn)
        appearance = try container.decode(Appearance.self, forKey: .appearance)
        water = try container.decode(WaterRanges.self, forKey: .water)
        sources = try container.decode([Source].self, forKey: .sources)
        valuesArePlaceholders = try container.decode(Bool.self, forKey: .valuesArePlaceholders)
        try validate()
    }

    public var adultSizeLabel: String {
        String(format: "%.2f in adult size", adultSizeIn)
    }

    public var genus: String {
        scientificName.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
    }

    public var shrimpGenus: ShrimpGenus? {
        ShrimpGenus(rawValue: genus.lowercased())
    }

    private func validate() throws {
        switch (kind, appearance) {
        case (.fish, .fish), (.shrimp, .shrimp):
            break
        default:
            throw CreatureError.appearanceDoesNotMatchKind
        }
        guard appearance.lengthIn == adultSizeIn else {
            throw CreatureError.adultSizeDoesNotMatchLook
        }
        let words = scientificName.split(whereSeparator: \.isWhitespace)
        guard words.count >= 2 else {
            throw CreatureError.scientificNameNeedsGenusAndSpecies
        }
        try water.validate()
    }
}

public enum ShrimpLookCatalog {
    public static let cherryID = "cherry-shrimp"
    public static let crystalRedID = "crystal-red-shrimp"
    public static let defaultColonyCount = 10
    public static let performanceColonyCount = 30

    public static let tailFanMedium = 0.28

    public static var cherry: Creature {
        bundledCreature(id: cherryID)
    }

    public static var crystalRed: Creature {
        bundledCreature(id: crystalRedID)
    }

    public static func creature(id: String) -> Creature? {
        SpeciesCatalog.bundled.creature(id: id)
    }

    private static func bundledCreature(id: String) -> Creature {
        guard let creature = creature(id: id) else {
            preconditionFailure("species.json is missing \(id).")
        }
        return creature
    }
}
