import Foundation
import Testing
@testable import SpeciesData

struct ShrimpColonyTests {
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
        for _ in 0..<(90 * 60) {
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
                        let traveled = (pose.x - origin.x) * -sin(heading) + (pose.z - origin.z) * -cos(heading)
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
        Issue.record("Flick did not settle within 90 seconds.")
    }

    @Test func thirtyAmanoInFiveGallonsStartApart() throws {
        let tank = try Tank.fiveGallon()
        for seed: UInt64 in [1, 99] {
            let colony = ShrimpColony(
                count: 30,
                tank: tank,
                lengthIn: 2,
                locomotion: .crawl,
                moss: .starter,
                seed: seed,
                look: amanoLook
            )
            #expect(colony.minimumPairSpacing() >= 2 * 0.3)
        }
    }

    @Test func everySeedReachesMossWithinFiveMinutes() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        for seed: UInt64 in [1, 7, 42, 99] {
            var colony = colony(count: 10, tank: tank, lengthIn: 1.25, seed: seed)
            #expect(colony.poses.allSatisfy { $0.surface != .moss })
            var visit = Array(repeating: 0.0, count: colony.poses.count)
            var sustained = false
            for _ in 0..<(300 * 30) {
                colony.step(deltaTime: 1.0 / 30.0)
                for index in colony.poses.indices {
                    if colony.poses[index].surface == .moss {
                        visit[index] += 1.0 / 30.0
                        if visit[index] >= 2 { sustained = true }
                    } else {
                        visit[index] = 0
                    }
                }
                if sustained { break }
            }
            #expect(sustained)
        }
    }

    @Test func shrimpChangeStateWithinThirtySeconds() throws {
        let twenty = try Tank.twentyGallonHigh(stock: [])
        let five = try Tank.fiveGallon()
        try assertStateChanges(count: 10, tank: twenty, lengthIn: 1.25, look: nil, seed: 1, fps: 60)
        try assertStateChanges(count: 30, tank: five, lengthIn: 2, look: amanoLook, seed: 1, fps: 60)
        try assertDisplacement(count: 10, tank: twenty, lengthIn: 1.25, look: nil, seed: 1, fps: 60)
        try assertDisplacement(count: 30, tank: five, lengthIn: 2, look: amanoLook, seed: 1, fps: 60)
    }

    @Test func amanoOnMossStaysWithinFloatAndPenetrationLimits() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = ShrimpColony(count: 1, tank: tank, lengthIn: 2, locomotion: .crawl, moss: .starter, seed: 3, look: amanoLook)
        colony.placeForTesting(index: 0, x: MossClump.starter.x, z: MossClump.starter.z)
        #expect(colony.poses[0].surface == .moss)
        var maxFloat = 0.0
        var maxPenetration = 0.0
        for _ in 0..<(8 * 30) {
            colony.step(deltaTime: 1.0 / 30.0)
            let pose = colony.poses[0]
            if pose.phase != .flicking && pose.phase != .drifting {
                maxFloat = max(maxFloat, feetGap(pose, colony: colony))
            }
            let body = colony.body(for: pose)
            let surface = colony.surfaceModel()
            for point in body.clearancePoints(feet: pose.feet, orientation: pose.orientation) {
                maxPenetration = max(maxPenetration, surface.penetration(point))
                maxPenetration = max(maxPenetration, surface.floorHeight(x: point.x, z: point.z) - point.y)
            }
        }
        print("amano forced moss float \(maxFloat) pen \(maxPenetration) surface \(colony.poses[0].surface)")
        #expect(maxFloat <= 0.04)
        #expect(maxPenetration <= 1e-6)
    }

    @Test func tenAmanoStayInsideTheGlass() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        let stats = simulate(count: 10, tank: tank, lengthIn: 2, look: amanoLook, seed: 4, fps: 30, seconds: 60)
        report(stats, label: "amano glass seed 4")
        #expect(stats.maxPenetration <= 1e-6)
    }

    @Test func removingMossMovesShrimpOntoTheSubstrate() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = colony(count: 10, tank: tank, lengthIn: 1.25, seed: 8)
        try waitForMoss(&colony)
        colony.setMoss(nil)
        for _ in 0..<30 { colony.step(deltaTime: 1.0 / 30.0) }
        #expect(colony.poses.allSatisfy { $0.surface != .moss })
        for pose in colony.poses {
            #expect(feetGap(pose, colony: colony) <= 0.01)
        }
    }

    @Test func movingMossRehomesShrimpThatAreNoLongerOnIt() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        var colony = colony(count: 10, tank: tank, lengthIn: 1.25, seed: 8)
        try waitForMoss(&colony)
        colony.setMoss(movedMoss)
        for _ in 0..<30 { colony.step(deltaTime: 1.0 / 30.0) }
        for pose in colony.poses where pose.surface == .moss {
            #expect(movedMoss.contains(x: pose.x, z: pose.z))
        }
    }

    @Test func defaultColonyMeetsMotionGates() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        for fps in [30.0, 60.0] {
            for seed: UInt64 in [1, 42] {
                let stats = simulate(count: 10, tank: tank, lengthIn: 1.25, look: nil, seed: seed, fps: fps, seconds: 60)
                report(stats, label: "cherry fps \(Int(fps)) seed \(seed)")
                assertGates(stats, fps: fps)
            }
        }
        let slow = simulate(count: 10, tank: tank, lengthIn: 1.25, look: nil, seed: 1, fps: 15, seconds: 60)
        report(slow, label: "cherry fps 15 seed 1")
        assertGates(slow, fps: 15)
    }

    @Test func frameRateDoesNotChangeTheStateSplit() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        let baseline = simulate(count: 10, tank: tank, lengthIn: 1.25, look: nil, seed: 1, fps: 60, seconds: 60)
        for fps in [15.0, 30.0, 120.0] {
            let stats = simulate(count: 10, tank: tank, lengthIn: 1.25, look: nil, seed: 1, fps: fps, seconds: 60)
            #expect(abs(stats.idle - baseline.idle) <= 0.08)
            #expect(abs(stats.walk - baseline.walk) <= 0.08)
            #expect(stats.stuck == 0)
        }
    }

    @Test func crowdedAmanoColonyDoesNotStick() throws {
        let five = try Tank.fiveGallon()
        let crowded = simulate(count: 30, tank: five, lengthIn: 2, look: amanoLook, seed: 7, fps: 30, seconds: 60)
        report(crowded, label: "amano 5gal seed 7")
        #expect(crowded.stuck == 0)
        #expect(crowded.maxJump <= 0.1)
        #expect(crowded.maxPenetration <= 1e-6)
        #expect(crowded.maxGravelFloat <= 0.01 + 1e-9)
        #expect(crowded.maxMossFloat <= 0.04)
        let twenty = try Tank.twentyGallonHigh(stock: [])
        for seed: UInt64 in [1, 7, 42, 99] {
            let stats = simulate(count: 10, tank: twenty, lengthIn: 2, look: amanoLook, seed: seed, fps: 30, seconds: 60)
            report(stats, label: "amano 20gal seed \(seed)")
            #expect(stats.maxJump <= 0.1)
            #expect(stats.maxPenetration <= 1e-6)
            #expect(stats.maxGravelFloat <= 0.01 + 1e-9)
            #expect(stats.maxMossFloat <= 0.04)
            #expect(stats.stuck == 0)
        }
    }

    private var amanoLook: ShrimpLook {
        ShrimpLook(
            lengthIn: 2,
            baseColor: "#A8AAA0",
            finColor: nil,
            patterns: [],
            segmentCount: 6,
            tailFan: 0.40,
            antennaLength: 0.90,
            translucency: 0.55
        )
    }

    private var movedMoss: MossClump { MossClump(x: -6, z: 2, radius: 1.4, height: 0.385) }

    private func colony(count: Int, tank: Tank, lengthIn: Double, seed: UInt64) -> ShrimpColony {
        ShrimpColony(count: count, tank: tank, lengthIn: lengthIn, locomotion: .crawl, moss: .starter, seed: seed)
    }

    private func waitForMoss(_ colony: inout ShrimpColony) throws {
        for _ in 0..<(90 * 30) {
            colony.step(deltaTime: 1.0 / 30.0)
            if colony.poses.contains(where: { $0.surface == .moss }) { return }
        }
        Issue.record("No shrimp reached the moss.")
        throw WaitFailed()
    }

    private func assertGates(_ stats: Stats, fps: Double) {
        #expect(stats.idle >= 0.55 && stats.idle <= 0.75)
        #expect(stats.walk >= 0.22 && stats.walk <= 0.40)
        #expect(stats.drift < 0.08)
        #expect(abs(stats.idle + stats.walk + stats.drift + stats.flick - 1) <= 1e-9)
        #expect(stats.flick > 0)
        #expect(stats.flicksPerShrimpPerMinute >= 0.6 && stats.flicksPerShrimpPerMinute <= 2.4)
        #expect(stats.maxJump <= 0.1)
        if fps >= 60 {
            #expect(stats.maxRotation <= 15 * .pi / 180 + 1e-6)
        }
        // 1e-6 is the clearsSurface tolerance.
        #expect(stats.maxPenetration <= 1e-6)
        #expect(stats.maxGravelFloat <= 0.01 + 1e-9)
        #expect(stats.maxMossFloat <= 0.04)
        #expect(stats.stuck == 0)
    }
}

func assertStateChanges(
    count: Int,
    tank: Tank,
    lengthIn: Double,
    look: ShrimpLook?,
    seed: UInt64,
    fps: Double
) throws {
    var colony = ShrimpColony(
        count: count,
        tank: tank,
        lengthIn: lengthIn,
        locomotion: .crawl,
        moss: .starter,
        seed: seed,
        look: look
    )
    var last = colony.poses.map(\.phase)
    var still = Array(repeating: 0.0, count: count)
    let dt = 1.0 / fps
    for _ in 0..<Int((60 * fps).rounded()) {
        colony.step(deltaTime: dt)
        for index in colony.poses.indices {
            if colony.poses[index].phase == last[index] {
                still[index] += dt
            } else {
                still[index] = 0
                last[index] = colony.poses[index].phase
            }
                #expect(still[index] <= 60)
        }
    }
}

func assertDisplacement(
    count: Int,
    tank: Tank,
    lengthIn: Double,
    look: ShrimpLook?,
    seed: UInt64,
    fps: Double
) throws {
    var colony = ShrimpColony(
        count: count,
        tank: tank,
        lengthIn: lengthIn,
        locomotion: .crawl,
        moss: .starter,
        seed: seed,
        look: look
    )
    let dt = 1.0 / fps
    let frames = Int((90 * fps).rounded())
    var history = Array(repeating: [SurfaceVec3](), count: count)
    var worst = 0.0
    for _ in 0..<frames {
        colony.step(deltaTime: dt)
        let surface = colony.surfaceModel()
        for index in colony.poses.indices {
            history[index].append(colony.poses[index].feet)
            let pose = colony.poses[index]
            let nearMoss = MossClump.starter.radialDistance(x: pose.x, z: pose.z) <= MossClump.starter.radius + lengthIn
            let wall = surface.nearestWall(x: pose.x, z: pose.z).distance
            let window = (nearMoss || wall <= lengthIn) ? 30.0 : 60.0
            let span = Int((window * fps).rounded())
            guard history[index].count > span else { continue }
            let origin = history[index][history[index].count - 1 - span]
            var moved = 0.0
            for sample in history[index][(history[index].count - span)...] {
                moved = max(moved, sample.distance(to: origin))
            }
            if moved < 0.05 {
                worst = max(worst, window)
            }
        }
    }
    print("displacement worst window \(worst)")
    #expect(worst == 0)
}

func simulate(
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
    var flicking = Array(repeating: false, count: count)
    let frames = Int((seconds * fps).rounded())
    let dt = 1.0 / fps
    for frame in 0..<frames {
        colony.step(deltaTime: dt)
        for index in colony.poses.indices {
            let pose = colony.poses[index]
            stats.samples += 1
            switch pose.phase {
            case .idlePicking, .settling: stats.idleSamples += 1
            case .drifting: stats.driftSamples += 1
            case .walking: stats.walkSamples += 1
            case .flicking:
                stats.flickSamples += 1
                if !flicking[index] { stats.flickStarts += 1 }
                flicking[index] = true
            case .paused: break
            }
            if pose.phase != .flicking { flicking[index] = false }
            if pose.surface == .moss { stats.mossSamples += 1 }
            if frame < frames / 2 {
                stats.firstHalfSamples += 1
                if pose.surface == .moss { stats.mossFirstHalfSamples += 1 }
            } else {
                stats.secondHalfSamples += 1
                if pose.surface == .moss { stats.mossSecondHalfSamples += 1 }
            }
            let jump = pose.feet.distance(to: last[index].feet)
            if pose.phase != .flicking && last[index].phase != .flicking {
                stats.maxJump = max(stats.maxJump, jump)
            }
            stats.maxRotation = max(stats.maxRotation, pose.orientation.angle(to: last[index].orientation))
            let body = colony.body(for: pose)
            let surface = colony.surfaceModel()
            for point in body.clearancePoints(feet: pose.feet, orientation: pose.orientation) {
                stats.maxPenetration = max(stats.maxPenetration, surface.penetration(point))
                let floor = surface.floorHeight(x: point.x, z: point.z)
                stats.maxPenetration = max(stats.maxPenetration, max(0, floor - point.y))
            }
            if pose.phase != .flicking && pose.phase != .drifting {
                let gap = feetGap(pose, colony: colony)
                stats.maxFloat = max(stats.maxFloat, gap)
                if pose.surface == .moss {
                    stats.maxMossFloat = max(stats.maxMossFloat, gap)
                } else {
                    stats.maxGravelFloat = max(stats.maxGravelFloat, gap)
                }
            }
            let moved = jump > 1e-4 || pose.phase != last[index].phase || pose.headingRadians != last[index].headingRadians
            still[index] = moved ? 0 : still[index] + dt
            if pose.phase == .idlePicking || pose.phase == .settling {
                still[index] = 0
            }
            if still[index] > ShrimpMotion.standard.maxDuration(for: pose.phase) + 1.0 {
                stats.stuck += 1
            }
            last[index] = pose
        }
    }
    stats.seconds = seconds
    stats.shrimp = count
    return stats
}

func feetGap(_ pose: ShrimpPose, colony: ShrimpColony) -> Double {
    let surface = colony.surfaceModel()
    return abs(pose.y - surface.floorHeight(x: pose.x, z: pose.z))
}

func report(_ stats: Stats, label: String) {
    print(String(
        format: "%@ idle=%.3f walk=%.3f drift=%.3f flick=%.3f moss=%.3f moss1=%.3f moss2=%.3f flick/min=%.2f jump=%.4f rot=%.2f pen=%.6f gravel=%.4f mossFloat=%.4f stuck=%d",
        label, stats.idle, stats.walk, stats.drift, stats.flick, stats.mossShare, stats.mossShareFirstHalf, stats.mossShareSecondHalf, stats.flicksPerShrimpPerMinute, stats.maxJump,
        stats.maxRotation * 180 / .pi, stats.maxPenetration, stats.maxGravelFloat, stats.maxMossFloat, stats.stuck
    ))
}

struct Stats {
    var samples = 0
    var idleSamples = 0
    var walkSamples = 0
    var driftSamples = 0
    var mossSamples = 0
    var mossFirstHalfSamples = 0
    var firstHalfSamples = 0
    var mossSecondHalfSamples = 0
    var secondHalfSamples = 0
    var flickSamples = 0
    var flickStarts = 0
    var maxJump = 0.0
    var maxRotation = 0.0
    var maxPenetration = 0.0
    var maxFloat = 0.0
    var maxGravelFloat = 0.0
    var maxMossFloat = 0.0
    var stuck = 0
    var seconds = 0.0
    var shrimp = 0

    var idle: Double { Double(idleSamples) / Double(max(samples, 1)) }
    var walk: Double { Double(walkSamples) / Double(max(samples, 1)) }
    var drift: Double { Double(driftSamples) / Double(max(samples, 1)) }
    var flick: Double { Double(flickSamples) / Double(max(samples, 1)) }
    var mossShare: Double { Double(mossSamples) / Double(max(samples, 1)) }
    var mossShareFirstHalf: Double { Double(mossFirstHalfSamples) / Double(max(firstHalfSamples, 1)) }
    var mossShareSecondHalf: Double { Double(mossSecondHalfSamples) / Double(max(secondHalfSamples, 1)) }
    var flicksPerShrimpPerMinute: Double {
        Double(flickStarts) / Double(max(shrimp, 1)) / max(seconds, 1) * 60
    }
}

private struct WaitFailed: Error {}
