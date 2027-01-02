import Testing
@testable import SpeciesData

struct TankSceneBuilderTests {
    @Test func defaultPlanColonyCountIsTen() throws {
        let tank = try Tank.twentyGallonHigh()
        let plan = TankSceneBuilder.make(tank: tank, creatures: SpeciesCatalog.bundled.creatures, seed: 1)
        #expect(ShrimpLookCatalog.defaultColonyCount == 10)
        #expect(plan.shrimpCount == 10)
        #expect(plan.colony.poses.count == 10)
        #expect(plan.colony.moss != nil)
    }

    @Test func stockTenThenThirtyChangesPlanColonyCount() throws {
        let catalog = SpeciesCatalog.bundled.creatures
        var tank = try Tank.twentyGallonHigh()
        tank.stock = [StockItem(speciesId: ShrimpLookCatalog.cherryID, count: ShrimpLookCatalog.defaultColonyCount)]
        let off = TankSceneBuilder.make(tank: tank, creatures: catalog, seed: 2)
        #expect(off.shrimpCount == 10)
        #expect(off.colony.poses.count == 10)

        tank.stock = [StockItem(speciesId: ShrimpLookCatalog.cherryID, count: ShrimpLookCatalog.performanceColonyCount)]
        let on = TankSceneBuilder.make(tank: tank, creatures: catalog, seed: 2)
        #expect(on.shrimpCount == 30)
        #expect(on.colony.poses.count == 30)
    }

    @Test func sameSeedGivesTheSamePlan() throws {
        let tank = try Tank.twentyGallonHigh()
        let creatures = SpeciesCatalog.bundled.creatures
        let first = TankSceneBuilder.make(tank: tank, creatures: creatures, seed: 11)
        let second = TankSceneBuilder.make(tank: tank, creatures: creatures, seed: 11)
        #expect(first.shrimpCount == second.shrimpCount)
        #expect(first.colony.poses == second.colony.poses)
        #expect(first.colony.moss == second.colony.moss)
        #expect(first.look?.id == second.look?.id)
        #expect(first.bodyLook == second.bodyLook)
    }

    @Test func nilMossArgumentLeavesTheColonyWithoutMoss() throws {
        let tank = try Tank.twentyGallonHigh()
        let plan = TankSceneBuilder.make(
            tank: tank,
            creatures: SpeciesCatalog.bundled.creatures,
            seed: 5,
            moss: nil
        )
        #expect(plan.colony.moss == nil)
    }

    @Test func planColonyBodiesIncludeShrimpBodyParts() throws {
        let tank = try Tank.twentyGallonHigh()
        let plan = TankSceneBuilder.make(tank: tank, creatures: SpeciesCatalog.bundled.creatures, seed: 3)
        let pose = try #require(plan.colony.poses.first)
        let body = plan.colony.body(for: pose)
        let names = Set(body.parts.map(\.name))
        #expect(names.contains("carapace"))
        #expect(names.contains("antenna-left"))
        #expect(names.contains("antenna-right"))
        #expect(names.contains("leg-0"))
        #expect(names.contains("leg-5"))
        #expect(names.contains("tail-fan-0"))
        #expect(names.contains("segment-0"))
    }

    @Test func missingStockedSpeciesAddsZeroShrimp() throws {
        let tank = try Tank.twentyGallonHigh(
            stock: [StockItem(speciesId: "missing-shrimp", count: 10)]
        )
        let plan = TankSceneBuilder.make(tank: tank, creatures: SpeciesCatalog.bundled.creatures, seed: 4)
        #expect(plan.shrimpCount == 0)
        #expect(plan.look == nil)
        #expect(plan.colony.poses.isEmpty)
    }

    @Test func shrimpLookReadsTheCherryAppearance() {
        guard case .shrimp(let look) = ShrimpLookCatalog.cherry.appearance else {
            Issue.record("Cherry shrimp look is missing.")
            return
        }
        #expect(TankSceneBuilder.shrimpLook(ShrimpLookCatalog.cherry) == look)
    }
}
