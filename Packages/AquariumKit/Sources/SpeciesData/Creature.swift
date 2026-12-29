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
}

public struct Creature: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var commonName: String
    public var kind: CreatureKind
    public var locomotion: Locomotion
    public var adultSizeIn: Double
    public var appearance: Appearance
    public var valuesArePlaceholders: Bool

    public init(
        id: String,
        commonName: String,
        kind: CreatureKind,
        locomotion: Locomotion,
        adultSizeIn: Double,
        appearance: Appearance,
        valuesArePlaceholders: Bool
    ) throws {
        self.id = id
        self.commonName = commonName
        self.kind = kind
        self.locomotion = locomotion
        self.adultSizeIn = adultSizeIn
        self.appearance = appearance
        self.valuesArePlaceholders = valuesArePlaceholders
        try validate()
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        commonName = try container.decode(String.self, forKey: .commonName)
        kind = try container.decode(CreatureKind.self, forKey: .kind)
        locomotion = try container.decode(Locomotion.self, forKey: .locomotion)
        adultSizeIn = try container.decode(Double.self, forKey: .adultSizeIn)
        appearance = try container.decode(Appearance.self, forKey: .appearance)
        valuesArePlaceholders = try container.decode(Bool.self, forKey: .valuesArePlaceholders)
        try validate()
    }

    public var adultSizeLabel: String {
        String(format: "%.2f in adult size", adultSizeIn)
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
    }
}

public enum ShrimpLookCatalog {
    public static let cherryID = "cherry-shrimp"
    public static let defaultColonyCount = 10
    public static let performanceColonyCount = 30

    public static let tailFanMedium = 0.28
    public static let tailFanWide = 0.40

    public static let all: [Creature] = [
        cherry, blueDream, yellow, amano, crystalRed,
    ]

    public static let cherry = creature(
        id: cherryID,
        name: "Cherry shrimp",
        lengthIn: 1.25,
        baseColor: "#D9343A",
        patterns: [],
        tailFan: tailFanMedium,
        antennaLength: 0.80,
        opacity: 0.90
    )

    public static let blueDream = creature(
        id: "blue-dream-shrimp",
        name: "Blue dream shrimp",
        lengthIn: 1.25,
        baseColor: "#3E78C4",
        patterns: [],
        tailFan: tailFanMedium,
        antennaLength: 0.80,
        opacity: 0.95
    )

    public static let yellow = creature(
        id: "yellow-shrimp",
        name: "Yellow shrimp",
        lengthIn: 1.25,
        baseColor: "#E8C443",
        patterns: [],
        tailFan: tailFanMedium,
        antennaLength: 0.80,
        opacity: 0.90
    )

    public static let amano = creature(
        id: "amano-shrimp",
        name: "Amano shrimp",
        lengthIn: 2.00,
        baseColor: "#A8AAA0",
        patterns: [
            Pattern(kind: .stripe, region: .lateralLine, color: "#E6E1CF"),
            Pattern(kind: .spots, region: .lateralLine, color: "#754F43"),
        ],
        tailFan: tailFanWide,
        antennaLength: 0.90,
        opacity: 0.45
    )

    public static let crystalRed = creature(
        id: "crystal-red-shrimp",
        name: "Crystal red shrimp",
        lengthIn: 1.20,
        baseColor: "#EDE6DA",
        patterns: [
            Pattern(kind: .band, region: .full, color: "#C8433C"),
        ],
        tailFan: tailFanMedium,
        antennaLength: 0.75,
        opacity: 0.95
    )

    public static func creature(id: String) -> Creature? {
        all.first { $0.id == id }
    }

    private static func creature(
        id: String,
        name: String,
        lengthIn: Double,
        baseColor: String,
        patterns: [Pattern],
        tailFan: Double,
        antennaLength: Double,
        opacity: Double
    ) -> Creature {
        let look = ShrimpLook(
            lengthIn: lengthIn,
            baseColor: baseColor,
            finColor: nil,
            patterns: patterns,
            segmentCount: 6,
            tailFan: tailFan,
            antennaLength: antennaLength,
            translucency: 1 - opacity
        )
        return try! Creature(
            id: id,
            commonName: name,
            kind: .shrimp,
            locomotion: .crawl,
            adultSizeIn: lengthIn,
            appearance: .shrimp(look),
            valuesArePlaceholders: true
        )
    }
}
