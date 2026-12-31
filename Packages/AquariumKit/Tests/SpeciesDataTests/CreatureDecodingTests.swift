import Foundation
import Testing
@testable import SpeciesData

struct CreatureDecodingTests {
    @Test func shrimpLookDecodesSnakeCaseKeys() throws {
        let json = """
        {
          "length_in": 1.25,
          "base_color": "#D9343A",
          "fin_color": null,
          "patterns": [],
          "segment_count": 6,
          "tail_fan": 0.28,
          "antenna_length": 0.80,
          "translucency": 0.10
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let look = try decoder.decode(ShrimpLook.self, from: json)
        #expect(look.lengthIn == 1.25)
        #expect(look.baseColor == "#D9343A")
        #expect(look.finColor == nil)
        #expect(look.resolvedFinColor == "#D9343A")
        #expect(look.segmentCount == 6)
        #expect(look.translucency == 0.10)
    }

    @Test func appearanceDecodesExactlyOneShrimpLook() throws {
        let json = """
        {
          "shrimp": {
            "length_in": 1.25,
            "base_color": "#D9343A",
            "patterns": [],
            "segment_count": 6,
            "tail_fan": 0.28,
            "antenna_length": 0.80,
            "translucency": 0.10
          }
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let appearance = try decoder.decode(Appearance.self, from: json)
        guard case .shrimp(let look) = appearance else {
            Issue.record("Expected a shrimp appearance")
            return
        }
        #expect(look.baseColor == "#D9343A")
    }

    @Test func appearanceRejectsFishAndShrimpTogether() {
        let json = """
        {
          "fish": { "length_in": 3.0 },
          "shrimp": {
            "length_in": 1.25,
            "base_color": "#D9343A",
            "patterns": [],
            "segment_count": 6,
            "tail_fan": 0.28,
            "antenna_length": 0.80,
            "translucency": 0.10
          }
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        #expect(throws: CreatureError.appearanceMustContainOneLook) {
            try decoder.decode(Appearance.self, from: json)
        }
    }

    @Test func creatureRejectsAdultSizeThatDoesNotMatchLook() {
        let look = ShrimpLook(
            lengthIn: 1.25,
            baseColor: "#D9343A",
            finColor: nil,
            patterns: [],
            segmentCount: 6,
            tailFan: 0.28,
            antennaLength: 0.8,
            translucency: 0.1
        )
        #expect(throws: CreatureError.adultSizeDoesNotMatchLook) {
            try Creature(
                id: "cherry-shrimp",
                commonName: "Cherry shrimp",
                scientificName: "Neocaridina davidi",
                interbreedGroup: nil,
                kind: .shrimp,
                locomotion: .crawl,
                adultSizeIn: 2,
                appearance: .shrimp(look),
                water: try WaterRanges(),
                sources: [],
                valuesArePlaceholders: true
            )
        }
    }

    @Test func fishFixtureDecodesWithNilShrimpGenus() throws {
        let json = """
        {
          "id": "zebra-danio",
          "common_name": "Zebra danio",
          "scientific_name": "Danio rerio",
          "interbreed_group": null,
          "kind": "fish",
          "locomotion": "swim",
          "adult_size_in": 1.5,
          "values_are_placeholders": true,
          "water": {
            "temp_c": { "min": null, "max": null },
            "pH": { "min": null, "max": null },
            "gh_degrees": { "min": null, "max": null },
            "kh_degrees": { "min": null, "max": null },
            "tds_ppm": { "min": null, "max": null }
          },
          "sources": [],
          "appearance": {
            "fish": { "length_in": 1.5 }
          }
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let danio = try decoder.decode(Creature.self, from: json)
        #expect(danio.kind == .fish)
        #expect(danio.scientificName == "Danio rerio")
        #expect(danio.genus == "Danio")
        #expect(danio.shrimpGenus == nil)
    }

    @Test func creatureRejectsOneWordScientificName() {
        let look = ShrimpLook(
            lengthIn: 1.25,
            baseColor: "#D9343A",
            finColor: nil,
            patterns: [],
            segmentCount: 6,
            tailFan: 0.28,
            antennaLength: 0.8,
            translucency: 0.1
        )
        #expect(throws: CreatureError.scientificNameNeedsGenusAndSpecies) {
            try Creature(
                id: "cherry-shrimp",
                commonName: "Cherry shrimp",
                scientificName: "Neocaridina",
                interbreedGroup: nil,
                kind: .shrimp,
                locomotion: .crawl,
                adultSizeIn: 1.25,
                appearance: .shrimp(look),
                water: try WaterRanges(),
                sources: [],
                valuesArePlaceholders: true
            )
        }
    }

    @Test func bundledLooksAreLabeledPlaceholders() throws {
        let catalog = try SpeciesCatalog.loadBundled()
        #expect(catalog.creatures.count == 5)
        #expect(catalog.creatures.allSatisfy { $0.valuesArePlaceholders })
        #expect(catalog.creature(id: "cherry-shrimp")?.adultSizeIn == 1.25)
        #expect(catalog.creature(id: "amano-shrimp")?.appearance.lengthIn == 2)
    }
}
