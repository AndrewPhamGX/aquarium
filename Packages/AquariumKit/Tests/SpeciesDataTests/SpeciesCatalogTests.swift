import Testing
@testable import SpeciesData

struct SpeciesCatalogTests {
    @Test func bundledCatalogIncludesCherryShrimpAtAdultSize() throws {
        let catalog = try SpeciesCatalog.loadBundled()
        let shrimp = try #require(catalog.creature(id: SpeciesCatalog.cherryShrimpID))
        #expect(shrimp.commonName == "Cherry shrimp")
        #expect(shrimp.adultSizeIn == 1.25)
        #expect(shrimp.kind == .shrimp)
        #expect(shrimp.locomotion == .crawl)
        #expect(shrimp.valuesArePlaceholders)
        #expect(shrimp.appearance.lengthIn == shrimp.adultSizeIn)
        #expect(catalog.creatures.count == 5)
        #expect(catalog.creatures.allSatisfy { $0.valuesArePlaceholders })
        #expect(catalog.creature(id: "amano-shrimp")?.adultSizeIn == 2)
    }
}
