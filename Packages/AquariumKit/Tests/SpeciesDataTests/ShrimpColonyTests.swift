import Testing
@testable import SpeciesData

struct ShrimpColonyTests {
    @Test func colonyStaysInsideTheTankAndOnASurfaceForSixtySeconds() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = ShrimpColony(
            count: 10,
            tank: tank,
            lengthIn: 1.25,
            locomotion: .crawl,
            moss: .starter
        )
        var time = 0.0
        while time <= 60 {
            colony.step(deltaTime: 0.1)
            #expect(colony.allInsideTank())
            #expect(colony.noneFloating())
            time += 0.1
        }
    }

    @Test func colonyUsesSubstrateMossAndGlass() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = ShrimpColony(
            count: 10,
            tank: tank,
            lengthIn: 1.25,
            locomotion: .crawl,
            moss: .starter
        )
        var surfaces = Set<String>()
        for _ in 0..<800 {
            colony.step(deltaTime: 0.1)
            for pose in colony.poses {
                surfaces.insert(String(describing: pose.surface))
            }
        }
        #expect(surfaces.contains("substrate"))
        #expect(surfaces.contains("moss"))
        #expect(surfaces.contains(where: { $0.hasPrefix("glass") }))
    }

    @Test func flickReturnsTheShrimpToASurface() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = ShrimpColony(
            count: 1,
            tank: tank,
            lengthIn: 1.25,
            locomotion: .crawl,
            moss: .starter
        )
        var sawFlick = false
        for _ in 0..<2000 {
            colony.step(deltaTime: 0.05)
            if colony.poses[0].phase == .flicking {
                sawFlick = true
            }
            if sawFlick, colony.poses[0].phase == .crawling {
                #expect(colony.noneFloating())
                return
            }
        }
        #expect(sawFlick)
    }

    @Test func removingMossMovesShrimpOntoTheSubstrate() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = ShrimpColony(
            count: 10,
            tank: tank,
            lengthIn: 1.25,
            locomotion: .crawl,
            moss: .starter
        )
        for _ in 0..<400 {
            colony.step(deltaTime: 0.1)
        }
        colony.setMoss(nil)
        #expect(colony.poses.allSatisfy { $0.surface != .moss })
        #expect(colony.noneFloating())
        #expect(colony.allInsideTank())
    }

    @Test func movingMossRehomesShrimpThatAreNoLongerOnIt() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = ShrimpColony(
            count: 10,
            tank: tank,
            lengthIn: 1.25,
            locomotion: .crawl,
            moss: .starter
        )
        for _ in 0..<400 {
            colony.step(deltaTime: 0.1)
        }
        colony.setMoss(MossClump(x: -6, z: 2, radius: 1.4, height: 1.1))
        #expect(colony.noneFloating())
        for pose in colony.poses where pose.surface == .moss {
            let dx = pose.x + 6
            let dz = pose.z - 2
            #expect(dx * dx + dz * dz <= 1.4 * 1.4)
        }
    }

    @Test func unknownLocomotionStaysStationary() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = ShrimpColony(
            count: 1,
            tank: tank,
            lengthIn: 1.25,
            locomotion: .swim,
            moss: .starter
        )
        let start = colony.poses[0]
        colony.step(deltaTime: 1)
        #expect(colony.poses[0].x == start.x)
        #expect(colony.poses[0].z == start.z)
        #expect(colony.poses[0].phase == .paused)
    }
}
