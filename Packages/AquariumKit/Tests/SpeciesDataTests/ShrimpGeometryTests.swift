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

    @Test func crystalRedBandEncirclesItsSegment() throws {
        let creature = ShrimpLookCatalog.crystalRed
        guard case .shrimp(let look) = creature.appearance else {
            Issue.record("Crystal red shrimp look is missing.")
            return
        }
        let body = ShrimpBody.make(look: look, lengthIn: creature.adultSizeIn, antennaAngle: 0, tailCurl: 0)
        let segments = body.parts.filter { $0.name.hasPrefix("segment-") }
        let bands = body.parts.filter { $0.name.contains("-band-") }
        #expect(bands.count == segments.count)
        for band in bands {
            let segmentName = band.name.replacingOccurrences(of: "pattern-0-band-", with: "segment-")
            let segment = try #require(segments.first { $0.name == segmentName })
            guard case .ellipsoid = segment.primitive else {
                Issue.record("Segment is not an ellipsoid.")
                return
            }
            let bandExtent = extent(of: band)
            let segmentExtent = extent(of: segment)
            #expect(bandExtent.x + 1e-9 >= segmentExtent.x)
            #expect(bandExtent.y + 1e-9 >= segmentExtent.y)
            #expect(bandExtent.z < segmentExtent.z)
            #expect(abs(band.center.x - segment.center.x) <= 1e-9)
            #expect(abs(band.center.y - segment.center.y) <= 1e-9)
            #expect(abs(band.center.z - segment.center.z) <= 1e-9)
            #expect(bandExtent.minY > 0)
        }
    }

    @Test func mixedStockIsRejectedForTheSceneColony() throws {
        let mixed = try Tank.twentyGallonHigh(stock: [
            StockItem(speciesId: "cherry-shrimp", count: 4),
            StockItem(speciesId: "amano-shrimp", count: 2),
        ])
        let single = try Tank.twentyGallonHigh(stock: [
            StockItem(speciesId: "cherry-shrimp", count: 4),
        ])
        #expect(!mixed.hasSingleSpeciesStock)
        #expect(single.hasSingleSpeciesStock)
        var tank = single
        #expect(tank.addStock(StockItem(speciesId: "amano-shrimp", count: 1)) == false)
        #expect(tank.stock.count == 1)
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

private func extent(of part: ShrimpPart) -> (x: Double, y: Double, z: Double, minY: Double) {
    let body = ShrimpBody(lengthIn: 1, parts: [part])
    let points = body.worldPoints(feet: .zero, orientation: .identity)
    let xs = points.map(\.x)
    let ys = points.map(\.y)
    let zs = points.map(\.z)
    return (
        (xs.max() ?? 0) - (xs.min() ?? 0),
        (ys.max() ?? 0) - (ys.min() ?? 0),
        (zs.max() ?? 0) - (zs.min() ?? 0),
        ys.min() ?? 0
    )
}

