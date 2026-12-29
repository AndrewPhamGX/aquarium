import Foundation
import Testing
@testable import SpeciesData

struct TankTests {
    @Test func twentyGallonHighVolumeIsAboutNineteenPointNineFiveGallons() throws {
        let tank = try Tank.twentyGallonHigh()
        #expect(tank.name == "20 gal")
        #expect(tank.lengthIn == 24)
        #expect(tank.widthIn == 12)
        #expect(tank.heightIn == 16)
        #expect(abs(tank.gallons - 19.95) < 0.01)
    }

    @Test func rejectsNonPositiveDimensions() {
        #expect(throws: TankError.invalidDimension) {
            try Tank(
                name: "bad",
                lengthIn: 0,
                widthIn: 12,
                heightIn: 16,
                waterType: .freshwater
            )
        }
        #expect(throws: TankError.invalidDimension) {
            try Tank(
                name: "bad",
                lengthIn: 24,
                widthIn: -1,
                heightIn: 16,
                waterType: .freshwater
            )
        }
        #expect(throws: TankError.invalidDimension) {
            try Tank(
                name: "bad",
                lengthIn: 24,
                widthIn: 12,
                heightIn: 0,
                waterType: .freshwater
            )
        }
    }

    @Test func rejectsNonFiniteDimensions() {
        #expect(throws: TankError.invalidDimension) {
            try Tank(
                name: "bad",
                lengthIn: .infinity,
                widthIn: 12,
                heightIn: 16,
                waterType: .freshwater
            )
        }
        #expect(throws: TankError.invalidDimension) {
            try Tank(
                name: "bad",
                lengthIn: 24,
                widthIn: .nan,
                heightIn: 16,
                waterType: .freshwater
            )
        }
    }

    @Test func decodeRejectsInvalidDimensions() throws {
        let json = """
        {
          "id": "00000000-0000-0000-0000-000000000001",
          "name": "bad",
          "lengthIn": 0,
          "widthIn": 12,
          "heightIn": 16,
          "waterType": "freshwater",
          "stock": [],
          "decor": []
        }
        """.data(using: .utf8)!

        #expect(throws: TankError.invalidDimension) {
            try JSONDecoder().decode(Tank.self, from: json)
        }
    }
}
