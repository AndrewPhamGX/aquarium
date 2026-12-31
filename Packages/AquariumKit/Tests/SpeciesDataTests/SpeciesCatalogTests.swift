import Testing
@testable import SpeciesData

struct SpeciesCatalogTests {
    @Test func bundledCatalogIncludesCherryShrimpAtAdultSize() throws {
        let catalog = try SpeciesCatalog.loadBundled()
        let shrimp = try #require(catalog.creature(id: SpeciesCatalog.cherryShrimpID))
        #expect(shrimp.commonName == "Cherry shrimp")
        #expect(shrimp.scientificName == "Neocaridina davidi")
        #expect(shrimp.genus == "Neocaridina")
        #expect(shrimp.shrimpGenus == .neocaridina)
        #expect(shrimp.adultSizeIn == 1.25)
        #expect(shrimp.kind == .shrimp)
        #expect(shrimp.locomotion == .crawl)
        #expect(shrimp.valuesArePlaceholders)
        #expect(shrimp.appearance.lengthIn == shrimp.adultSizeIn)
        #expect(catalog.creatures.count == 5)
        #expect(catalog.creatures.allSatisfy { $0.valuesArePlaceholders })
        #expect(catalog.creature(id: "amano-shrimp")?.adultSizeIn == 2)
        #expect(catalog.creature(id: "amano-shrimp")?.shrimpGenus == .caridina)
        #expect(catalog.creature(id: "crystal-red-shrimp")?.shrimpGenus == .caridina)
    }

    @Test func bundledJSONDecodesAllFiveSpecies() throws {
        let catalog = try SpeciesCatalog.loadBundled()
        #expect(catalog.creatures.map(\.id) == [
            "cherry-shrimp",
            "blue-dream-shrimp",
            "yellow-shrimp",
            "amano-shrimp",
            "crystal-red-shrimp",
        ])
        let neocaridinaIDs = ["cherry-shrimp", "blue-dream-shrimp", "yellow-shrimp"]
        let neocaridinaGroups = neocaridinaIDs.compactMap { catalog.creature(id: $0)?.interbreedGroup }
        #expect(neocaridinaGroups == ["neocaridina-davidi", "neocaridina-davidi", "neocaridina-davidi"])
        #expect(Set(neocaridinaGroups).count == 1)
        #expect(catalog.creature(id: "amano-shrimp")?.interbreedGroup == nil)
        #expect(catalog.creature(id: "crystal-red-shrimp")?.interbreedGroup == nil)
        for creature in catalog.creatures {
            #expect(creature.valuesArePlaceholders)
            #expect(creature.sources.isEmpty)
            #expect(creature.water.tempC?.min == nil)
            #expect(creature.water.tempC?.max == nil)
            #expect(creature.water.pH?.min == nil)
            #expect(creature.water.pH?.max == nil)
            #expect(creature.water.ghDegrees?.min == nil)
            #expect(creature.water.ghDegrees?.max == nil)
            #expect(creature.water.khDegrees?.min == nil)
            #expect(creature.water.khDegrees?.max == nil)
            #expect(creature.water.tdsPpm?.min == nil)
            #expect(creature.water.tdsPpm?.max == nil)
            #expect(SpeciesValueFormat.text(creature.water.tempC) == "Unknown")
            #expect(SpeciesValueFormat.text(creature.water.pH?.min) == "Unknown")
        }
        #expect(ShrimpLookCatalog.cherry.id == SpeciesCatalog.cherryShrimpID)
        #expect(ShrimpLookCatalog.crystalRed.id == "crystal-red-shrimp")
        #expect(catalog.creature(id: "cherry-shrimp")?.shrimpGenus == .neocaridina)
        #expect(catalog.creature(id: "blue-dream-shrimp")?.shrimpGenus == .neocaridina)
        #expect(catalog.creature(id: "yellow-shrimp")?.shrimpGenus == .neocaridina)
        #expect(catalog.creature(id: "amano-shrimp")?.shrimpGenus == .caridina)
        #expect(catalog.creature(id: "crystal-red-shrimp")?.shrimpGenus == .caridina)
    }
}
