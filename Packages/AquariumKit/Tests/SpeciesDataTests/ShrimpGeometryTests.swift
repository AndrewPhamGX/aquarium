import Testing
@testable import SpeciesData

struct ShrimpGeometryTests {
    @Test func snoutToTailIsExactlyOneBodyLength() {
        for length in [1.20, 1.25, 2.00] {
            let spec = ShrimpBodySpec(lengthIn: length, antennaLength: 0.8, tailFan: 0.28)
            #expect(abs(ShrimpGeometry.snoutToTailLength(spec: spec) - length) < 1e-12)
        }
    }

    @Test func mossDomeMatchesTheSharedHeightProfile() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        let surface = AquariumSurface(tank: tank, moss: .starter)
        let moss = MossClump.starter
        #expect(abs(surface.floorHeight(x: moss.x, z: moss.z) - (surface.gravelY + moss.height)) < 1e-12)
        #expect(abs(moss.domeHeight(x: moss.x + moss.radius, z: moss.z)) < 1e-12)
        let mid = moss.domeHeight(x: moss.x + moss.radius * 0.5, z: moss.z)
        #expect(abs(mid - moss.height * 0.75 * 0.75) < 1e-12)
    }

    @Test func splitMix64IsDeterministicForTheSameSeed() {
        var a = SplitMix64(seed: 42)
        var b = SplitMix64(seed: 42)
        var c = SplitMix64(seed: 43)
        #expect(a.next() == b.next())
        #expect(a.next() != c.next())
    }
}
