import Testing
@testable import SpeciesData

struct TankPreviewTests {
    @Test func defaultPreviewColonyCountIsTen() throws {
        let tank = try Tank.twentyGallonHigh()
        let preview = TankPreview.make(tank: tank, creatures: SpeciesCatalog.bundled.creatures, seed: 1)
        #expect(TankPreview.defaultColonyCount == 10)
        #expect(preview.colonyCount == 10)
        #expect(preview.shrimpEntityCount == 10)
        #expect(preview.colony.poses.count == 10)
        #expect(tank.stock.map(\.count).reduce(0, +) == 10)
    }

    @Test func performanceToggleYieldsThirtyThenDefaultEntities() throws {
        let catalog = SpeciesCatalog.bundled.creatures
        let onTank = try TankPreview.previewTank(performanceColony: true)
        let on = TankPreview.make(tank: onTank, creatures: catalog, seed: 2)
        #expect(TankPreview.colonyCount(performanceColony: true) == 30)
        #expect(on.colonyCount == 30)
        #expect(on.shrimpEntityCount == 30)
        #expect(on.colony.poses.count == 30)

        let offTank = try TankPreview.previewTank(performanceColony: false)
        let off = TankPreview.make(tank: offTank, creatures: catalog, seed: 2)
        #expect(TankPreview.colonyCount(performanceColony: false) == 10)
        #expect(off.colonyCount == 10)
        #expect(off.shrimpEntityCount == 10)
        #expect(off.colony.poses.count == 10)
    }

    @Test func previewUsesShrimpColonyAndShrimpBodyNotACapsule() throws {
        let tank = try Tank.twentyGallonHigh()
        let preview = TankPreview.make(tank: tank, creatures: SpeciesCatalog.bundled.creatures, seed: 3)
        #expect(preview.colony.moss == .starter)
        #expect(preview.moss.height == 0.385)
        let pose = try #require(preview.colony.poses.first)
        let body = preview.colony.body(for: pose)
        let names = Set(body.parts.map(\.name))
        #expect(names.contains("carapace"))
        #expect(names.contains("antenna-left"))
        #expect(names.contains("antenna-right"))
        #expect(names.contains("leg-0"))
        #expect(names.contains("leg-5"))
        #expect(names.contains("tail-fan-0"))
        #expect(names.contains("segment-0"))
        #expect(body.parts.count > 10)
        #expect(body.parts.contains { $0.name == "capsule" } == false)
    }

    @Test func previewAndARShareTheSameColonySurface() throws {
        let tank = try Tank.twentyGallonHigh()
        let preview = TankPreview.make(tank: tank, creatures: SpeciesCatalog.bundled.creatures, seed: 11)
        let surface = preview.colony.surfaceModel()
        #expect(surface.moss == MossClump.starter)
        #expect(surface.gravelY == AquariumSurface(tank: tank, moss: .starter).gravelY)
        let mesh = try #require(surface.mossMesh())
        let peak = try #require(mesh.positions.map(\.y).max())
        #expect(abs(peak - (surface.gravelY + MossClump.starter.height)) <= 1e-9)
        #expect(preview.colony.look.baseColor == "#D9343A")
    }
}
