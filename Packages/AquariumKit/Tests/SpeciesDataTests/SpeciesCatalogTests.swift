import Testing
@testable import SpeciesData

struct SpeciesCatalogTests {
    @Test func bundledCatalogIncludesPlaceholderFishWithLabeledAdultLength() throws {
        let catalog = try SpeciesCatalog.loadBundled()
        let fish = try #require(catalog.species(id: SpeciesCatalog.placeholderFishID))
        #expect(fish.commonName == "Placeholder fish")
        #expect(fish.adultLengthIn == 3.0)
        #expect(fish.adultLengthLabel == "3.0 in adult length")
    }
}
