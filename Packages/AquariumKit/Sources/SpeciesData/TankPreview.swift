import Foundation

public struct TankPreview: Sendable {
    public var tank: Tank
    public var look: Creature
    public var colonyCount: Int
    public var moss: MossClump
    public var colony: ShrimpColony

    public var shrimpEntityCount: Int { colony.poses.count }

    public static var defaultColonyCount: Int { ShrimpLookCatalog.defaultColonyCount }
    public static var performanceColonyCount: Int { ShrimpLookCatalog.performanceColonyCount }

    public static func colonyCount(performanceColony: Bool) -> Int {
        performanceColony ? performanceColonyCount : defaultColonyCount
    }

    public static func make(
        tank: Tank,
        creatures: [Creature],
        seed: UInt64
    ) -> TankPreview {
        let creaturesByID = Dictionary(uniqueKeysWithValues: creatures.map { ($0.id, $0) })
        let stocked = tank.stock.filter { $0.count > 0 }
        let firstSpecies = stocked.first?.speciesId
        var look = ShrimpLookCatalog.cherry
        var count = 0
        for item in stocked where item.speciesId == firstSpecies {
            look = creaturesByID[item.speciesId]
                ?? ShrimpLookCatalog.creature(id: item.speciesId)
                ?? look
            count += item.count
        }
        let bodyLook: ShrimpLook
        if case .shrimp(let shrimpLook) = look.appearance {
            bodyLook = shrimpLook
        } else if case .shrimp(let shrimpLook) = ShrimpLookCatalog.cherry.appearance {
            bodyLook = shrimpLook
        } else {
            preconditionFailure("Cherry shrimp look is required.")
        }
        let moss = MossClump.starter
        let colony = ShrimpColony(
            count: count,
            tank: tank,
            lengthIn: look.adultSizeIn,
            locomotion: look.locomotion,
            moss: moss,
            seed: seed,
            look: bodyLook
        )
        return TankPreview(
            tank: tank,
            look: look,
            colonyCount: count,
            moss: moss,
            colony: colony
        )
    }

    public static func previewTank(performanceColony: Bool, lookID: String = ShrimpLookCatalog.cherryID) throws -> Tank {
        try Tank.twentyGallonHigh(
            stock: [StockItem(speciesId: lookID, count: colonyCount(performanceColony: performanceColony))]
        )
    }
}
