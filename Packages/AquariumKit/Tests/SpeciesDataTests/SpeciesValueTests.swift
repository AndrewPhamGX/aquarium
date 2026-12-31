import Foundation
import Testing
@testable import SpeciesData

struct SpeciesValueTests {
    @Test func waterRangeRejectsMinGreaterThanMax() {
        #expect(throws: CreatureError.waterRangeMinGreaterThanMax) {
            try OptionalRange(min: 8, max: 6)
        }
        #expect(throws: CreatureError.waterRangeMinGreaterThanMax) {
            try WaterRanges(tempC: try OptionalRange(min: 26, max: 22))
        }
    }

    @Test func decodingRejectsWaterRangeMinGreaterThanMax() {
        let json = """
        {
          "temp_c": { "min": 28, "max": 20 }
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        #expect(throws: CreatureError.waterRangeMinGreaterThanMax) {
            try decoder.decode(WaterRanges.self, from: json)
        }
    }

    @Test func missingWaterValueFormatsAsUnknown() throws {
        #expect(SpeciesValueFormat.text(nil as Double?) == "Unknown")
        #expect(SpeciesValueFormat.text(nil as String?) == "Unknown")
        #expect(SpeciesValueFormat.text(nil as OptionalRange?) == "Unknown")
        #expect(SpeciesValueFormat.text(try OptionalRange()) == "Unknown")
        #expect(SpeciesValueFormat.text(0) == "0")
        #expect(SpeciesValueFormat.text(0) != "Unknown")
        #expect(SpeciesValueFormat.text(try OptionalRange(min: 0, max: 0)) == "0")
    }

    @Test func halfOpenMinRangeFormatsAsAtLeast() throws {
        #expect(SpeciesValueFormat.text(try OptionalRange(min: 6.5, max: nil)) == "≥ 6.5")
    }

    @Test func halfOpenMaxRangeFormatsAsAtMost() throws {
        #expect(SpeciesValueFormat.text(try OptionalRange(min: nil, max: 8)) == "≤ 8")
    }

    @Test func waterRangesDecodePHAndPartialBounds() throws {
        let json = """
        {
          "temp_c": { "min": 22, "max": 26 },
          "pH": { "min": 6.5, "max": null },
          "gh_degrees": { "min": null, "max": 8 }
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let water = try decoder.decode(WaterRanges.self, from: json)
        #expect(water.tempC?.min == 22)
        #expect(water.tempC?.max == 26)
        #expect(water.pH?.min == 6.5)
        #expect(water.pH?.max == nil)
        #expect(water.ghDegrees?.min == nil)
        #expect(water.ghDegrees?.max == 8)
        #expect(water.khDegrees == nil)
        #expect(water.tdsPpm == nil)
        #expect(SpeciesValueFormat.text(water.tempC) == "22–26")
        #expect(SpeciesValueFormat.text(water.pH) == "≥ 6.5")
        #expect(SpeciesValueFormat.text(water.ghDegrees) == "≤ 8")
        #expect(SpeciesValueFormat.text(water.khDegrees) == "Unknown")
    }

    @Test func colonyUsesTheJSONCherryLook() throws {
        let catalog = try SpeciesCatalog.loadBundled()
        let cherry = try #require(catalog.creature(id: SpeciesCatalog.cherryShrimpID))
        guard case .shrimp(let jsonLook) = cherry.appearance else {
            Issue.record("Cherry shrimp look is missing from species.json.")
            return
        }
        #expect(jsonLook.baseColor == "#D9343A")
        #expect(jsonLook.tailFan == ShrimpLookCatalog.tailFanMedium)
        #expect(jsonLook.antennaLength == 0.80)
        #expect(jsonLook.translucency == 0.10)
        #expect(ShrimpLookCatalog.cherryLook(lengthIn: cherry.adultSizeIn) == jsonLook)

        let tank = try Tank.twentyGallonHigh(stock: [])
        var fromJSON = ShrimpColony(
            count: 4,
            tank: tank,
            lengthIn: cherry.adultSizeIn,
            locomotion: cherry.locomotion,
            moss: .starter,
            seed: 11,
            look: jsonLook
        )
        var fromCatalogDefault = ShrimpColony(
            count: 4,
            tank: tank,
            lengthIn: cherry.adultSizeIn,
            locomotion: cherry.locomotion,
            moss: .starter,
            seed: 11
        )
        #expect(fromCatalogDefault.look == jsonLook)
        for _ in 0..<90 {
            fromJSON.step(deltaTime: 1.0 / 30.0)
            fromCatalogDefault.step(deltaTime: 1.0 / 30.0)
        }
        #expect(fromJSON.poses == fromCatalogDefault.poses)
    }
}
