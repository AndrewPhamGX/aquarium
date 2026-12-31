import Foundation

public struct TankScenePlan: Sendable {
    public var tank: Tank
    public var look: Creature?
    public var bodyLook: ShrimpLook?
    public var colony: ShrimpColony
    public var moss: MossClump
    public var entityNames: [String]

    public var shrimpCount: Int { colony.poses.count }
}

public enum TankSceneBuilder {
    public static let rootName = "aquarium-scene"
    public static let glassName = "glass"
    public static let waterName = "water"
    public static let substrateName = "substrate"
    public static let mossName = "moss"
    public static let shrimpName = "shrimp"

    public static func shrimpEntityName(_ index: Int) -> String {
        "\(shrimpName)-\(index)"
    }

    public static func shrimpLook(_ creature: Creature) -> ShrimpLook {
        if case .shrimp(let look) = creature.appearance {
            return look
        }
        if case .shrimp(let look) = ShrimpLookCatalog.cherry.appearance {
            return look
        }
        preconditionFailure("Cherry shrimp look is required.")
    }

    public static func make(
        tank: Tank,
        creatures: [Creature],
        seed: UInt64
    ) -> TankScenePlan {
        let creaturesByID = Dictionary(uniqueKeysWithValues: creatures.map { ($0.id, $0) })
        let species = tank.stock.filter { $0.count > 0 }.map(\.speciesId)
        let firstSpecies = species.first
        var looks: [Creature] = []
        for item in tank.stock where item.speciesId == firstSpecies {
            guard item.count > 0, let creature = creaturesByID[item.speciesId] else {
                continue
            }
            looks.append(contentsOf: Array(repeating: creature, count: item.count))
        }

        let moss = MossClump.starter
        let lead = looks.first
        let bodyLook = lead.map(shrimpLook)
        let colony = ShrimpColony(
            count: looks.count,
            tank: tank,
            lengthIn: lead?.adultSizeIn ?? ShrimpLookCatalog.cherry.adultSizeIn,
            locomotion: lead?.locomotion ?? .crawl,
            moss: moss,
            seed: seed,
            look: bodyLook
        )
        var names = [glassName, waterName, substrateName, mossName]
        names.append(contentsOf: colony.poses.indices.map(shrimpEntityName))
        if let lead, let bodyLook {
            let parts = ShrimpBody.make(
                look: bodyLook,
                lengthIn: lead.adultSizeIn,
                antennaAngle: 0,
                tailCurl: 0
            ).parts.map(\.name)
            for index in colony.poses.indices {
                names.append(contentsOf: parts.map { "\(shrimpEntityName(index))/\($0)" })
            }
        }
        return TankScenePlan(
            tank: tank,
            look: lead,
            bodyLook: bodyLook,
            colony: colony,
            moss: moss,
            entityNames: names
        )
    }
}
