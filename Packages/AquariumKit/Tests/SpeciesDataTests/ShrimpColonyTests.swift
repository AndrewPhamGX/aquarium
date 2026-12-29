import Foundation
import Testing
@testable import SpeciesData

struct ShrimpColonyTests {
    private let seeds: [UInt64] = [1, 7, 42, 99]

    @Test func thirtyShrimpStartWithMinimumSpacing() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        let colony = colony(count: 30, tank: tank, lengthIn: 1.25, seed: 11)
        #expect(colony.minimumPairSpacing() >= ShrimpMotion.standard.minStartSpacing - 1e-9)
    }

    @Test func emptyCountStaysEmpty() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        #expect(colony(count: 0, tank: tank, lengthIn: 1.25, seed: 1).poses.isEmpty)
    }

    @Test func unknownLocomotionStaysStationary() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = ShrimpColony(count: 1, tank: tank, lengthIn: 1.25, locomotion: .swim, moss: .starter, seed: 3)
        let start = colony.poses[0]
        colony.step(deltaTime: 1)
        #expect(colony.poses[0].x == start.x)
        #expect(colony.poses[0].z == start.z)
        #expect(colony.poses[0].phase == .paused)
    }

    @Test func nonFiniteDeltaTimeIsIgnored() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = colony(count: 1, tank: tank, lengthIn: 1.25, seed: 4)
        let start = colony.poses[0]
        colony.step(deltaTime: .nan)
        colony.step(deltaTime: .infinity)
        #expect(colony.poses[0] == start)
    }

    @Test func flickMovesBackwardThenSettlesOnASurface() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = colony(count: 6, tank: tank, lengthIn: 1.25, seed: 21)
        var flickIndex: Int?
        var origin: ShrimpPose?
        var heading = 0.0
        var lifted = false
        var maxBack = 0.0
        for _ in 0..<(180 * 60) {
            let before = colony.poses
            colony.step(deltaTime: 1.0 / 60.0)
            for index in colony.poses.indices {
                let pose = colony.poses[index]
                if pose.phase == .flicking {
                    if flickIndex == nil {
                        flickIndex = index
                        origin = before[index]
                        heading = before[index].headingRadians
                    }
                    if flickIndex == index, let origin {
                        let backX = -sin(heading)
                        let backZ = -cos(heading)
                        let traveled = (pose.x - origin.x) * backX + (pose.z - origin.z) * backZ
                        maxBack = max(maxBack, traveled)
                        if pose.y > origin.y + 0.05 { lifted = true }
                    }
                }
                if flickIndex == index, pose.phase == .settling || pose.phase == .idlePicking || pose.phase == .walking {
                    #expect(lifted)
                    #expect(maxBack >= 1.25 * 2 - 0.08)
                    #expect(maxBack <= 1.25 * 3 + 0.05)
                    #expect(feetGap(pose, colony: colony) <= 0.01)
                    return
                }
            }
        }
        #expect(flickIndex != nil)
    }

    @Test func removingMossMovesShrimpOntoTheSubstrate() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = colony(count: 10, tank: tank, lengthIn: 1.25, seed: 8)
        try waitForMoss(&colony)
        colony.setMoss(nil)
        #expect(colony.poses.allSatisfy { $0.surface != .moss })
        for pose in colony.poses {
            #expect(feetGap(pose, colony: colony) <= 0.01)
        }
    }

    @Test func movingMossRehomesShrimpThatAreNoLongerOnIt() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = colony(count: 10, tank: tank, lengthIn: 1.25, seed: 8)
        try waitForMoss(&colony)
        let moved = MossClump(x: -6, z: 2, radius: 1.4, height: 0.77)
        colony.setMoss(moved)
        for pose in colony.poses where pose.surface == .moss {
            #expect(moved.contains(x: pose.x, z: pose.z))
        }
    }

    @Test func defaultColonyMeetsMotionRangesAtThreeFrameRates() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        for fps in [15.0, 30.0, 60.0] {
            for seed in seeds {
                let stats = simulate(count: 10, tank: tank, lengthIn: 1.25, look: nil, seed: seed, fps: fps, seconds: 180)
                report(stats, label: "cherry fps \(Int(fps)) seed \(seed)")
                #expect(stats.glass >= 0.05 && stats.glass <= 0.20)
                #expect(stats.idle >= 0.40)
                #expect(stats.maxJump <= 0.1)
                if fps >= 60 {
                    #expect(stats.maxRotation <= 15 * .pi / 180 + 1e-6)
                }
                #expect(stats.maxPenetration <= 1e-4)
                #expect(stats.maxFloat <= 0.01)
                #expect(stats.stuck == 0)
            }
        }
    }

    @Test func frameRateDoesNotChangeTheStateSplit() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        for seed in seeds {
            let baseline = simulate(count: 10, tank: tank, lengthIn: 1.25, look: nil, seed: seed, fps: 60, seconds: 60)
            for fps in [15.0, 30.0, 120.0] {
                let stats = simulate(count: 10, tank: tank, lengthIn: 1.25, look: nil, seed: seed, fps: fps, seconds: 60)
                #expect(abs(stats.idle - baseline.idle) <= 0.08)
                #expect(abs(stats.walk - baseline.walk) <= 0.08)
                #expect(abs(stats.glass - baseline.glass) <= 0.08)
                #expect(stats.stuck == 0)
            }
        }
    }

    @Test func crowdedColoniesDoNotStick() throws {
        let five = try Tank.fiveGallon()
        let twenty = try Tank.twentyGallonHigh(stock: [])
        let amano = ShrimpLook(
            lengthIn: 2,
            baseColor: "#A8AAA0",
            finColor: nil,
            patterns: [],
            segmentCount: 6,
            tailFan: 0.40,
            antennaLength: 0.90,
            translucency: 0.55
        )
        let crowded = simulate(count: 30, tank: five, lengthIn: 2, look: amano, seed: 7, fps: 30, seconds: 180)
        let cherries = simulate(count: 30, tank: twenty, lengthIn: 1.25, look: nil, seed: 7, fps: 30, seconds: 180)
        #expect(crowded.stuck == 0)
        #expect(cherries.stuck == 0)
        #expect(crowded.maxPenetration <= 1e-4)
        #expect(cherries.maxPenetration <= 1e-4)
    }

    private func colony(count: Int, tank: Tank, lengthIn: Double, seed: UInt64) -> ShrimpColony {
        ShrimpColony(count: count, tank: tank, lengthIn: lengthIn, locomotion: .crawl, moss: .starter, seed: seed)
    }

    private func waitForMoss(_ colony: inout ShrimpColony) throws {
        for _ in 0..<(180 * 30) {
            colony.step(deltaTime: 1.0 / 30.0)
            if colony.poses.contains(where: { $0.surface == .moss }) { return }
        }
        Issue.record("No shrimp reached the moss.")
        throw WaitFailed()
    }

    private func simulate(
        count: Int,
        tank: Tank,
        lengthIn: Double,
        look: ShrimpLook?,
        seed: UInt64,
        fps: Double,
        seconds: Double
    ) -> Stats {
        var colony = ShrimpColony(
            count: count,
            tank: tank,
            lengthIn: lengthIn,
            locomotion: .crawl,
            moss: .starter,
            seed: seed,
            look: look
        )
        var stats = Stats()
        var still = Array(repeating: 0.0, count: count)
        var last = colony.poses
        let frames = Int((seconds * fps).rounded())
        let dt = 1.0 / fps
        for _ in 0..<frames {
            colony.step(deltaTime: dt)
            for index in colony.poses.indices {
                let pose = colony.poses[index]
                stats.samples += 1
                switch pose.phase {
                case .idlePicking, .settling, .drifting: stats.idleSamples += 1
                case .walking: stats.walkSamples += 1
                case .glassVisit: stats.glassSamples += 1
                case .flicking: stats.flickSamples += 1
                case .paused: break
                }
                if pose.surface.isGlass { stats.glassSurfaceSamples += 1 }
                let jump = pose.feet.distance(to: last[index].feet)
                if pose.phase != .flicking && last[index].phase != .flicking {
                    stats.maxJump = max(stats.maxJump, jump)
                }
                let turn = pose.orientation.angle(to: last[index].orientation)
                stats.maxRotation = max(stats.maxRotation, turn)
                let body = colony.body(for: pose)
                let surface = colony.surfaceModel()
                for point in body.worldPoints(feet: pose.feet, orientation: pose.orientation) {
                    stats.maxPenetration = max(stats.maxPenetration, surface.penetration(point))
                    let floor = surface.floorHeight(x: point.x, z: point.z)
                    if !pose.surface.isGlass {
                        stats.maxPenetration = max(stats.maxPenetration, max(0, floor - point.y - 0.02))
                    }
                }
                if pose.phase != .flicking && pose.phase != .drifting {
                    stats.maxFloat = max(stats.maxFloat, feetGap(pose, colony: colony))
                }
                let moved = jump > 1e-4 || pose.phase != last[index].phase || pose.headingRadians != last[index].headingRadians
                still[index] = moved ? 0 : still[index] + dt
                if pose.phase == .idlePicking || pose.phase == .settling {
                    still[index] = 0
                }
                let limit = ShrimpMotion.standard.maxDuration(for: pose.phase) + 1.0
                if still[index] > limit { stats.stuck += 1 }
                last[index] = pose
            }
        }
        return stats
    }

    private func feetGap(_ pose: ShrimpPose, colony: ShrimpColony) -> Double {
        let surface = colony.surfaceModel()
        if pose.phase == .glassVisit {
            let lowest = colony.body(for: pose).lowestPoint(feet: pose.feet, orientation: pose.orientation)
            return abs(lowest - surface.floorHeight(x: pose.x, z: pose.z))
        }
        if pose.surface.isGlass, let wall = pose.surface.glassWall {
            return abs(surface.distanceToWall(wall, x: pose.x, z: pose.z))
        }
        return abs(pose.y - surface.floorHeight(x: pose.x, z: pose.z))
    }

    private func report(_ stats: Stats, label: String) {
        print(String(
            format: "%@ idle=%.3f walk=%.3f glass=%.3f flick=%.3f jump=%.4f rot=%.2f pen=%.5f float=%.4f stuck=%d",
            label, stats.idle, stats.walk, stats.glass, stats.flick, stats.maxJump, stats.maxRotation * 180 / .pi,
            stats.maxPenetration, stats.maxFloat, stats.stuck
        ))
    }
}

private struct Stats {
    var samples = 0
    var idleSamples = 0
    var walkSamples = 0
    var glassSamples = 0
    var glassSurfaceSamples = 0
    var flickSamples = 0
    var maxJump = 0.0
    var maxRotation = 0.0
    var maxPenetration = 0.0
    var maxFloat = 0.0
    var stuck = 0

    var idle: Double { Double(idleSamples) / Double(max(samples, 1)) }
    var walk: Double { Double(walkSamples) / Double(max(samples, 1)) }
    var glass: Double { Double(glassSurfaceSamples) / Double(max(samples, 1)) }
    var flick: Double { Double(flickSamples) / Double(max(samples, 1)) }
}

private struct WaitFailed: Error {}
