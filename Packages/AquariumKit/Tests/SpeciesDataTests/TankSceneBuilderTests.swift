import Testing
@testable import SpeciesData

struct TankSceneBuilderTests {
    @Test func defaultBuilderColonyCountIsTen() throws {
        let tank = try Tank.twentyGallonHigh()
        let plan = TankSceneBuilder.make(tank: tank, creatures: SpeciesCatalog.bundled.creatures, seed: 1)
        #expect(ShrimpLookCatalog.defaultColonyCount == 10)
        #expect(plan.shrimpCount == 10)
        #expect(plan.colony.poses.count == 10)
        #expect(plan.entityNames.filter { $0.hasPrefix("shrimp-") && !$0.contains("/") }.count == 10)
    }

    @Test func toggleStockTenThenThirtyChangesBuilderShrimpCount() throws {
        let catalog = SpeciesCatalog.bundled.creatures
        var tank = try Tank.twentyGallonHigh()
        tank.stock = [StockItem(speciesId: ShrimpLookCatalog.cherryID, count: ShrimpLookCatalog.defaultColonyCount)]
        let off = TankSceneBuilder.make(tank: tank, creatures: catalog, seed: 2)
        #expect(off.shrimpCount == 10)

        tank.stock = [StockItem(speciesId: ShrimpLookCatalog.cherryID, count: ShrimpLookCatalog.performanceColonyCount)]
        let on = TankSceneBuilder.make(tank: tank, creatures: catalog, seed: 2)
        #expect(on.shrimpCount == 30)
        #expect(on.entityNames.filter { $0.hasPrefix("shrimp-") && !$0.contains("/") }.count == 30)
    }

    @Test func arAndPreviewPlansShareEntityNamesAndCountsForTheSameTank() throws {
        let tank = try Tank.twentyGallonHigh()
        let creatures = SpeciesCatalog.bundled.creatures
        let previewPlan = TankSceneBuilder.make(tank: tank, creatures: creatures, seed: 11)
        let arPlan = TankSceneBuilder.make(tank: tank, creatures: creatures, seed: 11)
        #expect(previewPlan.entityNames == arPlan.entityNames)
        #expect(previewPlan.shrimpCount == arPlan.shrimpCount)
        #expect(previewPlan.entityNames.contains(TankSceneBuilder.substrateName))
        #expect(previewPlan.entityNames.contains(TankSceneBuilder.mossName))
        #expect(previewPlan.moss == .starter)
        #expect(previewPlan.moss.height == 0.385)
    }

    @Test func builderColonyBodiesIncludeShrimpBodyParts() throws {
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
        #expect(plan.entityNames.contains("shrimp-0/antenna-left"))
        #expect(plan.entityNames.contains("shrimp-0/leg-0"))
        #expect(plan.entityNames.contains("shrimp-0/tail-fan-0"))
    }

    @Test func missingStockedSpeciesAddsZeroShrimp() throws {
        let tank = try Tank.twentyGallonHigh(
            stock: [StockItem(speciesId: "missing-shrimp", count: 10)]
        )
        let plan = TankSceneBuilder.make(tank: tank, creatures: SpeciesCatalog.bundled.creatures, seed: 4)
        #expect(plan.shrimpCount == 0)
        #expect(plan.look == nil)
        #expect(plan.entityNames.filter { $0.hasPrefix("shrimp-") }.isEmpty)
    }

    @Test func shrimpLookReadsTheCherryAppearance() {
        guard case .shrimp(let look) = ShrimpLookCatalog.cherry.appearance else {
            Issue.record("Cherry shrimp look is missing.")
            return
        }
        #expect(TankSceneBuilder.shrimpLook(ShrimpLookCatalog.cherry) == look)
    }
}
