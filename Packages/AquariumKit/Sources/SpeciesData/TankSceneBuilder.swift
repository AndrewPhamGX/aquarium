import Foundation

public struct TankScenePlan: Sendable {
    public let tank: Tank
    public let look: Creature?
    public let bodyLook: ShrimpLook?
    public let colony: ShrimpColony

    public var shrimpCount: Int { colony.poses.count }
}

public enum TankSceneBuilder {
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
        seed: UInt64 = UInt64.random(in: UInt64.min...UInt64.max),
        moss: MossClump? = .starter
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
        return TankScenePlan(
            tank: tank,
            look: lead,
            bodyLook: bodyLook,
            colony: colony
        )
    }
}
