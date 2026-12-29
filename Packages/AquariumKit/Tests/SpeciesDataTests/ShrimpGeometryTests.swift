import Testing
@testable import SpeciesData

struct ShrimpGeometryTests {
    @Test func cherryAndAmanoLengthMatchTheLook() {
        let cherry = ShrimpBody.make(look: ShrimpLookCatalog.cherryLook(lengthIn: 1.25), lengthIn: 1.25, antennaAngle: 0, tailCurl: 0)
        let amanoLook = ShrimpLook(
            lengthIn: 2,
            baseColor: "#A8AAA0",
            finColor: nil,
            patterns: [],
            segmentCount: 6,
            tailFan: 0.40,
            antennaLength: 0.90,
            translucency: 0.55
        )
        let amano = ShrimpBody.make(look: amanoLook, lengthIn: 2, antennaAngle: 0, tailCurl: 0)
        #expect(abs(cherry.snoutToTailLength() - 1.25) <= 0.01)
        #expect(abs(amano.snoutToTailLength() - 2.00) <= 0.01)
    }

    @Test func mossTopFacesPointUp() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        let surface = AquariumSurface(tank: tank, moss: .starter)
        let mesh = try #require(surface.mossMesh())
        let capTriangles = 20
        for triangle in 0..<capTriangles {
            #expect(AquariumSurface.faceNormal(mesh, triangle: triangle).y > 0)
        }
        #expect(mesh.normals.allSatisfy { $0.y > 0 })
    }

    @Test func splitMix64IsDeterministicForTheSameSeed() {
        var a = SplitMix64(seed: 42)
        var b = SplitMix64(seed: 42)
        #expect(a.next() == b.next())
    }
}

