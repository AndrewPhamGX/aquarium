import Foundation
import Testing
@testable import SpeciesData

struct ShrimpColonyTests {
    private let seeds: [UInt64] = [1, 7, 42, 99]
    private let frame = 1.0 / 30.0

    @Test func geometryLengthAndSurfaceAreShared() {
        #expect(abs(ShrimpGeometry.snoutToTailLength(spec: .cherry) - 1.25) < 1e-12)
    }

    @Test func thirtyShrimpStartWithMinimumSpacing() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        let colony = makeColony(count: 30, tank: tank, lengthIn: 1.25, seed: 11)
        #expect(colony.minimumPairSpacing() >= ShrimpMotion.standard.minStartSpacing - 1e-9)
        #expect(Set(colony.poses.map { "\($0.x),\($0.z)" }).count == 30)
    }

    @Test func emptyCountStaysEmpty() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        let colony = makeColony(count: 0, tank: tank, lengthIn: 1.25, seed: 1)
        #expect(colony.poses.isEmpty)
    }

    @Test func unknownLocomotionStaysStationary() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = ShrimpColony(
            count: 1,
            tank: tank,
            lengthIn: 1.25,
            locomotion: .swim,
            moss: .starter,
            seed: 3
        )
        let start = colony.poses[0]
        colony.step(deltaTime: 1)
        #expect(colony.poses[0].x == start.x)
        #expect(colony.poses[0].z == start.z)
        #expect(colony.poses[0].phase == .paused)
    }

    @Test func nonFiniteDeltaTimeIsIgnored() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = makeColony(count: 1, tank: tank, lengthIn: 1.25, seed: 4)
        let start = colony.poses[0]
        colony.step(deltaTime: .nan)
        colony.step(deltaTime: .infinity)
        #expect(colony.poses[0] == start)
    }

    @Test func flickMovesBackwardThenSettlesOnASurface() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = makeColony(count: 4, tank: tank, lengthIn: 1.25, seed: 21)
        var sawFlick = false
        var flickStart: ShrimpPose?
        var flickDistance = 0.0
        var sawSettle = false
        for _ in 0..<Int(180 / frame) {
            let before = colony.poses
            colony.step(deltaTime: frame)
            for index in colony.poses.indices {
                if colony.poses[index].phase == .flicking {
                    if !sawFlick {
                        sawFlick = true
                        flickStart = before[index]
                    }
                    if let start = flickStart, index == 0 || before[index].phase == .flicking || colony.poses[index].phase == .flicking {
                        let dx = colony.poses[index].x - start.x
                        let dz = colony.poses[index].z - start.z
                        flickDistance = max(flickDistance, (dx * dx + dz * dz).squareRoot())
                    }
                }
                if sawFlick, colony.poses[index].phase == .settling {
                    sawSettle = true
                }
                if sawSettle, colony.poses[index].phase == .walking || colony.poses[index].phase == .idlePicking {
                    #expect(colony.noneFloating())
                    #expect(flickDistance >= 1.25 * 2.0 - 0.05)
                    #expect(flickDistance <= 1.25 * 3.0 + 0.15)
                    return
                }
            }
        }
        #expect(sawFlick)
        #expect(sawSettle)
    }

    @Test func removingMossMovesShrimpOntoTheSubstrate() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = makeColony(count: 10, tank: tank, lengthIn: 1.25, seed: 8)
        try waitUntilOnMoss(&colony)
        colony.setMoss(nil)
        #expect(colony.poses.allSatisfy { $0.surface != .moss })
        #expect(colony.noneFloating())
        #expect(colony.allInsideTank())
    }

    @Test func movingMossRehomesShrimpThatAreNoLongerOnIt() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = makeColony(count: 10, tank: tank, lengthIn: 1.25, seed: 8)
        try waitUntilOnMoss(&colony)
        let moved = MossClump(x: -6, z: 2, radius: 1.4, height: 0.77)
        colony.setMoss(moved)
        #expect(colony.noneFloating())
        for pose in colony.poses where pose.surface == .moss {
            #expect(moved.contains(x: pose.x, z: pose.z))
        }
    }

    @Test func defaultColonySimulationHoldsAcrossSeeds() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        for seed in seeds {
            let stats = try simulate(count: 10, tank: tank, lengthIn: 1.25, spec: .cherry, seed: seed)
            assertSimulation(stats, seed: seed, requireGlassVisit: true)
        }
    }

    @Test func amanoCanReachTheGlass() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        let spec = ShrimpBodySpec(lengthIn: 2.0, antennaLength: 0.90, tailFan: 0.40)
        var reached = false
        for seed in seeds {
            let stats = try simulate(count: 10, tank: tank, lengthIn: 2.0, spec: spec, seed: seed)
            assertSimulation(stats, seed: seed, requireGlassVisit: false)
            if stats.sawGlass {
                reached = true
            }
        }
        #expect(reached)
    }

    private func makeColony(count: Int, tank: Tank, lengthIn: Double, seed: UInt64) -> ShrimpColony {
        ShrimpColony(
            count: count,
            tank: tank,
            lengthIn: lengthIn,
            locomotion: .crawl,
            moss: .starter,
            seed: seed
        )
    }

    private func waitUntilOnMoss(_ colony: inout ShrimpColony) throws {
        for _ in 0..<Int(180 / frame) {
            colony.step(deltaTime: frame)
            if colony.poses.contains(where: { $0.surface == .moss }) {
                return
            }
        }
        Issue.record("No shrimp reached the moss.")
        throw WaitFailed()
    }

    private func simulate(
        count: Int,
        tank: Tank,
        lengthIn: Double,
        spec: ShrimpBodySpec,
        seed: UInt64
    ) throws -> SimulationStats {
        var colony = ShrimpColony(
            count: count,
            tank: tank,
            lengthIn: lengthIn,
            locomotion: .crawl,
            moss: .starter,
            seed: seed,
            spec: spec
        )
        var stats = SimulationStats()
        let steps = Int((180.0 / frame).rounded())
        for _ in 0..<steps {
            let before = colony.poses
            colony.step(deltaTime: frame)
            stats.maxPenetration = max(stats.maxPenetration, colony.maxGlassPenetration())
            stats.maxFloat = max(stats.maxFloat, colony.maxFeetToSurface())
            for index in colony.poses.indices {
                let pose = colony.poses[index]
                stats.samples += 1
                switch pose.phase {
                case .idlePicking, .settling:
                    stats.idle += 1
                case .walking:
                    stats.walk += 1
                case .glassVisit:
                    stats.glassPhase += 1
                case .flicking:
                    stats.flick += 1
                case .paused:
                    break
                }
                if pose.surface.isGlass {
                    stats.glass += 1
                    stats.sawGlass = true
                }
                let dx = pose.x - before[index].x
                let dy = pose.y - before[index].y
                let dz = pose.z - before[index].z
                let jump = (dx * dx + dy * dy + dz * dz).squareRoot()
                if pose.phase == .flicking || before[index].phase == .flicking {
                    stats.maxFlickJump = max(stats.maxFlickJump, jump)
                } else {
                    stats.maxJump = max(stats.maxJump, jump)
                }
            }
        }
        stats.endGlassFraction = Double(colony.poses.filter(\.surface.isGlass).count) / Double(max(colony.poses.count, 1))
        return stats
    }

    private func assertSimulation(_ stats: SimulationStats, seed: UInt64, requireGlassVisit: Bool) {
        let idle = stats.fraction(stats.idle)
        let walk = stats.fraction(stats.walk)
        let glass = stats.fraction(stats.glass)
        let flick = stats.fraction(stats.flick)
        print(
            String(
                format: "seed %llu idle=%.3f walk=%.3f glass=%.3f flick=%.3f maxJump=%.4f maxFlick=%.4f pen=%.6f float=%.4f endGlass=%.3f",
                seed,
                idle,
                walk,
                glass,
                flick,
                stats.maxJump,
                stats.maxFlickJump,
                stats.maxPenetration,
                stats.maxFloat,
                stats.endGlassFraction
            )
        )
        #expect(glass >= 0.05 && glass <= 0.20, "seed \(seed) glass \(glass)")
        #expect(idle >= 0.40, "seed \(seed) idle \(idle)")
        #expect(walk >= 0.12 && walk <= 0.40, "seed \(seed) walk \(walk)")
        #expect(flick > 0 && flick <= 0.12, "seed \(seed) flick \(flick)")
        #expect(stats.maxJump <= 0.1, "seed \(seed) jump \(stats.maxJump)")
        #expect(stats.maxPenetration <= 1e-6, "seed \(seed) penetration \(stats.maxPenetration)")
        #expect(stats.maxFloat <= 0.02, "seed \(seed) float \(stats.maxFloat)")
        #expect(stats.endGlassFraction <= 0.30, "seed \(seed) end glass \(stats.endGlassFraction)")
        if requireGlassVisit {
            #expect(stats.sawGlass, "seed \(seed) never reached glass")
        }
    }
}

private struct SimulationStats {
    var samples = 0
    var idle = 0
    var walk = 0
    var glass = 0
    var glassPhase = 0
    var flick = 0
    var maxJump = 0.0
    var maxFlickJump = 0.0
    var maxPenetration = 0.0
    var maxFloat = 0.0
    var endGlassFraction = 0.0
    var sawGlass = false

    func fraction(_ count: Int) -> Double {
        Double(count) / Double(max(samples, 1))
    }
}

private struct WaitFailed: Error {}
