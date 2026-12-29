import Foundation

public enum CrawlPhase: String, Equatable, Sendable {
    case idlePicking
    case walking
    case glassVisit
    case flicking
    case settling
    case paused
}

public struct ShrimpPose: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double
    public var headingRadians: Double
    public var headingX: Double
    public var headingY: Double
    public var headingZ: Double
    public var normalX: Double
    public var normalY: Double
    public var normalZ: Double
    public var surface: CrawlSurface
    public var phase: CrawlPhase
    public var antennaTwitch: Double
    public var antennaSwaySpeed: Double
    public var legPhase: Double
    public var tailCurl: Double

    public init(
        x: Double,
        y: Double,
        z: Double,
        headingRadians: Double,
        headingX: Double,
        headingY: Double,
        headingZ: Double,
        normalX: Double,
        normalY: Double,
        normalZ: Double,
        surface: CrawlSurface,
        phase: CrawlPhase,
        antennaTwitch: Double,
        antennaSwaySpeed: Double,
        legPhase: Double,
        tailCurl: Double
    ) {
        self.x = x
        self.y = y
        self.z = z
        self.headingRadians = headingRadians
        self.headingX = headingX
        self.headingY = headingY
        self.headingZ = headingZ
        self.normalX = normalX
        self.normalY = normalY
        self.normalZ = normalZ
        self.surface = surface
        self.phase = phase
        self.antennaTwitch = antennaTwitch
        self.antennaSwaySpeed = antennaSwaySpeed
        self.legPhase = legPhase
        self.tailCurl = tailCurl
    }

    public var feet: SurfaceVec3 { SurfaceVec3(x: x, y: y, z: z) }
    public var normal: SurfaceVec3 { SurfaceVec3(x: normalX, y: normalY, z: normalZ) }
    public var heading: SurfaceVec3 { SurfaceVec3(x: headingX, y: headingY, z: headingZ) }
}

private enum GlassVisitStage: Equatable, Sendable {
    case approaching
    case aligning
    case mounting
    case climbing
    case grazing
    case descending
    case dismounting
}

private struct ShrimpMind: Sendable {
    var rng: SplitMix64
    var elapsed: Double
    var phaseAge: Double
    var phaseLimit: Double
    var headingRadians: Double
    var glassStage: GlassVisitStage
    var glassWall: GlassWall
    var glassAlong: Double
    var glassHeight: Double
    var glassTargetHeight: Double
    var glassApproachX: Double
    var glassApproachZ: Double
    var flickDistance: Double
    var flickTraveled: Double
}

public struct ShrimpColony: Sendable {
    public private(set) var poses: [ShrimpPose]
    public var moss: MossClump?
    public var locomotion: Locomotion
    public var lengthIn: Double
    public var spec: ShrimpBodySpec
    public var motion: ShrimpMotion
    public let seed: UInt64

    private var minds: [ShrimpMind]
    private let tank: Tank

    public init(
        count: Int,
        tank: Tank,
        lengthIn: Double,
        locomotion: Locomotion,
        moss: MossClump?,
        seed: UInt64,
        spec: ShrimpBodySpec? = nil,
        motion: ShrimpMotion = .standard
    ) {
        self.tank = tank
        self.lengthIn = lengthIn
        self.locomotion = locomotion
        self.moss = moss
        self.seed = seed
        self.motion = motion
        self.spec = spec ?? ShrimpBodySpec(lengthIn: lengthIn, antennaLength: 0.80, tailFan: 0.28)
        self.poses = []
        self.minds = []

        var colonyRNG = SplitMix64(seed: seed)
        let surface = AquariumSurface(tank: tank, moss: moss)
        let starts = Self.spreadStarts(
            count: count,
            surface: surface,
            spec: self.spec,
            minSpacing: motion.minStartSpacing,
            rng: &colonyRNG
        )

        for index in 0..<count {
            var rng = SplitMix64(seed: seed &+ UInt64(index &+ 1) &* 0x9E37_79B9_7F4A_7C15)
            let heading = rng.range(0, .pi * 2)
            var mind = ShrimpMind(
                rng: rng,
                elapsed: 0,
                phaseAge: 0,
                phaseLimit: 0,
                headingRadians: heading,
                glassStage: .approaching,
                glassWall: .right,
                glassAlong: 0,
                glassHeight: surface.gravelY,
                glassTargetHeight: surface.gravelY + 1.8,
                glassApproachX: 0,
                glassApproachZ: 0,
                flickDistance: 0,
                flickTraveled: 0
            )
            var pose = Self.makePose(
                feet: starts[index],
                headingRadians: heading,
                surface: surface,
                phase: locomotion == .crawl ? .idlePicking : .paused,
                spec: self.spec
            )
            pose = Self.contain(pose, surface: surface, spec: self.spec, motion: motion)
            if locomotion == .crawl {
                mind.phaseLimit = mind.rng.range(motion.idleDuration.lowerBound, motion.idleDuration.upperBound)
            }
            poses.append(pose)
            minds.append(mind)
        }
    }

    public mutating func step(deltaTime: Double) {
        guard deltaTime.isFinite, deltaTime > 0 else { return }
        var remaining = min(deltaTime, motion.maxCatchUp)
        while remaining > 1e-9 {
            let dt = min(remaining, motion.maxStep)
            for index in poses.indices {
                advance(index: index, deltaTime: dt)
            }
            remaining -= dt
        }
    }

    public mutating func setMoss(_ moss: MossClump?) {
        self.moss = moss
        rehome()
    }

    public func surfaceModel() -> AquariumSurface {
        AquariumSurface(tank: tank, moss: moss)
    }

    public func allInsideTank() -> Bool {
        maxGlassPenetration() <= 1e-6
    }

    public func noneFloating() -> Bool {
        maxFeetToSurface() <= motion.feetTolerance
    }

    public func maxGlassPenetration() -> Double {
        let surface = surfaceModel()
        var worst = 0.0
        for pose in poses {
            for point in ShrimpGeometry.worldParts(
                spec: spec,
                feet: pose.feet,
                normal: pose.normal,
                heading: pose.heading
            ) {
                worst = max(worst, surface.penetration(point))
            }
        }
        return worst
    }

    public func maxFeetToSurface() -> Double {
        let surface = surfaceModel()
        var worst = 0.0
        for pose in poses {
            worst = max(worst, feetGap(pose, surface: surface))
        }
        return worst
    }

    public func minimumPairSpacing() -> Double {
        guard poses.count >= 2 else { return .infinity }
        var best = Double.infinity
        for i in poses.indices {
            for j in poses.indices where j > i {
                let dx = poses[i].x - poses[j].x
                let dz = poses[i].z - poses[j].z
                best = min(best, (dx * dx + dz * dz).squareRoot())
            }
        }
        return best
    }

    private mutating func rehome() {
        let surface = surfaceModel()
        for index in poses.indices {
            var pose = poses[index]
            if pose.surface == .moss || pose.surface == .substrate {
                let sample = surface.floorSample(x: pose.x, z: pose.z)
                pose = Self.makePose(
                    feet: sample.point,
                    headingRadians: minds[index].headingRadians,
                    surface: surface,
                    phase: pose.phase,
                    spec: spec,
                    antennaTwitch: pose.antennaTwitch,
                    antennaSwaySpeed: pose.antennaSwaySpeed,
                    legPhase: pose.legPhase,
                    tailCurl: pose.tailCurl
                )
            } else if pose.surface.isGlass, let wall = pose.surface.glassWall {
                if surface.distanceToWall(wall, x: pose.x, z: pose.z) > 0.05 {
                    let sample = surface.floorSample(x: pose.x, z: pose.z)
                    pose = Self.makePose(
                        feet: sample.point,
                        headingRadians: minds[index].headingRadians,
                        surface: surface,
                        phase: .idlePicking,
                        spec: spec
                    )
                    minds[index].phaseAge = 0
                    minds[index].phaseLimit = minds[index].rng.range(
                        motion.idleDuration.lowerBound,
                        motion.idleDuration.upperBound
                    )
                }
            }
            poses[index] = Self.contain(pose, surface: surface, spec: spec, motion: motion)
        }
    }

    private mutating func advance(index: Int, deltaTime: Double) {
        minds[index].elapsed += deltaTime
        minds[index].phaseAge += deltaTime
        var pose = poses[index]
        let sway = pose.phase == .walking || pose.phase == .glassVisit ? 14.0 : 5.0
        pose.antennaSwaySpeed = sway
        pose.antennaTwitch = sin(minds[index].elapsed * sway + Double(index) * 0.7)
        pose.legPhase = minds[index].elapsed * (pose.phase == .walking ? 10 : 3)

        guard locomotion == .crawl else {
            pose.phase = .paused
            pose.tailCurl = 0
            poses[index] = pose
            return
        }

        let surface = surfaceModel()
        switch pose.phase {
        case .idlePicking, .settling, .paused:
            pose.tailCurl = 0
            pose = stickToCurrentSurface(pose, mind: minds[index], surface: surface)
            if minds[index].phaseAge >= minds[index].phaseLimit {
                chooseNextPhase(index: index, pose: &pose, surface: surface)
            }
        case .walking:
            pose.tailCurl = 0
            pose = walkOnFloor(pose, index: index, deltaTime: deltaTime, surface: surface)
            if minds[index].phaseAge >= minds[index].phaseLimit {
                beginIdle(index: index, pose: &pose)
            }
        case .glassVisit:
            pose.tailCurl = 0
            pose = advanceGlassVisit(pose, index: index, deltaTime: deltaTime, surface: surface)
        case .flicking:
            pose = advanceFlick(pose, index: index, deltaTime: deltaTime, surface: surface)
        }

        pose.headingRadians = minds[index].headingRadians
        let previous = poses[index]
        let contained = Self.contain(pose, surface: surface, spec: spec, motion: motion)
        let correction = previous.feet.distance(to: contained.feet)
        if locomotion == .crawl, pose.phase != .flicking, previous.phase != .flicking, correction > 0.08 {
            var held = previous
            minds[index].headingRadians += .pi / 2
            held.headingRadians = minds[index].headingRadians
            poses[index] = held
        } else {
            poses[index] = contained
        }
    }

    private mutating func chooseNextPhase(index: Int, pose: inout ShrimpPose, surface: AquariumSurface) {
        if pose.phase == .settling {
            beginWalk(index: index, pose: &pose)
            return
        }
        let roll = minds[index].rng.unit()
        let idleCut = motion.idleWeight
        let walkCut = idleCut + motion.walkWeight
        let glassCut = walkCut + motion.glassWeight
        if roll < idleCut {
            beginIdle(index: index, pose: &pose)
        } else if roll < walkCut {
            beginWalk(index: index, pose: &pose)
        } else if roll < glassCut {
            beginGlassVisit(index: index, pose: &pose, surface: surface)
        } else {
            beginFlick(index: index, pose: &pose)
        }
    }

    private mutating func beginIdle(index: Int, pose: inout ShrimpPose) {
        pose.phase = .idlePicking
        minds[index].phaseAge = 0
        minds[index].phaseLimit = minds[index].rng.range(
            motion.idleDuration.lowerBound,
            motion.idleDuration.upperBound
        )
    }

    private mutating func beginWalk(index: Int, pose: inout ShrimpPose) {
        pose.phase = .walking
        minds[index].phaseAge = 0
        minds[index].phaseLimit = minds[index].rng.range(
            motion.walkDuration.lowerBound,
            motion.walkDuration.upperBound
        )
        minds[index].headingRadians += minds[index].rng.signed(motion.headingJitter)
        pose.headingRadians = minds[index].headingRadians
    }

    private mutating func beginGlassVisit(index: Int, pose: inout ShrimpPose, surface: AquariumSurface) {
        let nearest = surface.nearestWall(x: pose.x, z: pose.z)
        pose.phase = .glassVisit
        minds[index].phaseAge = 0
        minds[index].glassStage = .approaching
        minds[index].glassWall = nearest.wall
        minds[index].glassAlong = surface.alongWall(nearest.wall, x: pose.x, z: pose.z)
        minds[index].glassHeight = pose.y
        minds[index].glassTargetHeight = surface.gravelY + minds[index].rng.range(
            motion.glassGrazeHeight.lowerBound,
            motion.glassGrazeHeight.upperBound
        )
        minds[index].headingRadians = headingTowardWall(nearest.wall)
        pose.headingRadians = minds[index].headingRadians
    }

    private mutating func beginFlick(index: Int, pose: inout ShrimpPose) {
        pose.phase = .flicking
        minds[index].phaseAge = 0
        minds[index].phaseLimit = motion.flickDuration
        minds[index].flickDistance = lengthIn * minds[index].rng.range(
            motion.flickBodyLengths.lowerBound,
            motion.flickBodyLengths.upperBound
        )
        minds[index].flickTraveled = 0
        pose.tailCurl = 0
    }

    private mutating func walkOnFloor(
        _ pose: ShrimpPose,
        index: Int,
        deltaTime: Double,
        surface: AquariumSurface
    ) -> ShrimpPose {
        var next = pose
        minds[index].headingRadians += minds[index].rng.signed(0.15) * deltaTime
        applyFloorBias(index: index, pose: pose, surface: surface)
        let speed = motion.walkSpeedBodyLengths * lengthIn
        let hx = sin(minds[index].headingRadians)
        let hz = cos(minds[index].headingRadians)
        let x = pose.x + hx * speed * deltaTime
        let z = pose.z + hz * speed * deltaTime
        let sample = surface.floorSample(x: x, z: z)
        next = Self.makePose(
            feet: sample.point,
            headingRadians: minds[index].headingRadians,
            surface: surface,
            phase: .walking,
            spec: spec,
            antennaTwitch: pose.antennaTwitch,
            antennaSwaySpeed: pose.antennaSwaySpeed,
            legPhase: pose.legPhase,
            tailCurl: 0
        )
        return next
    }

    private mutating func applyFloorBias(index: Int, pose: ShrimpPose, surface: AquariumSurface) {
        let nearest = surface.nearestWall(x: pose.x, z: pose.z)
        if nearest.distance < lengthIn * 1.4 {
            let inward = headingAwayFromWall(nearest.wall)
            minds[index].headingRadians = blendHeading(minds[index].headingRadians, toward: inward, amount: 0.08)
        }
        if let moss, !moss.contains(x: pose.x, z: pose.z), minds[index].rng.chance(0.01) {
            let toward = atan2(moss.x - pose.x, moss.z - pose.z)
            minds[index].headingRadians = blendHeading(minds[index].headingRadians, toward: toward, amount: 0.2)
        }
        let centerPull = atan2(-pose.x, -pose.z)
        minds[index].headingRadians = blendHeading(minds[index].headingRadians, toward: centerPull, amount: 0.01)
    }

    private mutating func advanceGlassVisit(
        _ pose: ShrimpPose,
        index: Int,
        deltaTime: Double,
        surface: AquariumSurface
    ) -> ShrimpPose {
        let wall = minds[index].glassWall
        switch minds[index].glassStage {
        case .approaching:
            let before = surface.distanceToWall(wall, x: pose.x, z: pose.z)
            let next = walkTowardWall(pose, index: index, deltaTime: deltaTime, surface: surface, wall: wall)
            let after = surface.distanceToWall(wall, x: next.x, z: next.z)
            let reach = max(motion.glassApproachDistance, lengthIn * spec.antennaLength + lengthIn * 0.35)
            if after <= reach || after >= before - 1e-5 {
                minds[index].glassStage = .aligning
                minds[index].phaseAge = 0
                minds[index].headingRadians = headingAlongWall(wall)
            } else if minds[index].phaseAge > 8 {
                var aborted = next
                beginIdle(index: index, pose: &aborted)
                return aborted
            }
            return next
        case .aligning:
            minds[index].headingRadians = headingAlongWall(wall)
            let next = walkTowardWall(pose, index: index, deltaTime: deltaTime, surface: surface, wall: wall, heading: headingAlongWall(wall), stepTowardWall: true)
            let after = surface.distanceToWall(wall, x: next.x, z: next.z)
            if after <= lengthIn * 0.50 || minds[index].phaseAge > 2.5 {
                minds[index].glassStage = .mounting
                minds[index].phaseAge = 0
                minds[index].glassAlong = surface.alongWall(wall, x: next.x, z: next.z)
                minds[index].glassHeight = next.y
                minds[index].glassApproachX = next.x
                minds[index].glassApproachZ = next.z
            }
            return next
        case .mounting:
            let t = min(1, minds[index].phaseAge / 0.80)
            let wallPoint = wallPoint(wall: wall, along: minds[index].glassAlong, surface: surface)
            let x = minds[index].glassApproachX + (wallPoint.x - minds[index].glassApproachX) * t
            let z = minds[index].glassApproachZ + (wallPoint.z - minds[index].glassApproachZ) * t
            if t >= 1 {
                minds[index].glassStage = .climbing
                minds[index].phaseAge = 0
                minds[index].glassHeight = surface.floorHeight(x: wallPoint.x, z: wallPoint.z)
                return glassPose(
                    wall: wall,
                    along: minds[index].glassAlong,
                    y: minds[index].glassHeight,
                    heading: alongWallHeading(wall),
                    pose: pose,
                    surface: surface,
                    phase: .glassVisit
                )
            }
            let sample = surface.floorSample(x: x, z: z)
            var mounting = glassPose(
                wall: wall,
                along: surface.alongWall(wall, x: x, z: z),
                y: sample.point.y,
                heading: alongWallHeading(wall),
                pose: pose,
                surface: surface,
                phase: .glassVisit
            )
            mounting.x = sample.point.x
            mounting.z = sample.point.z
            mounting.surface = sample.surface
            return mounting
        case .climbing:
            let t = min(1, minds[index].phaseAge / motion.glassClimbDuration)
            let y = minds[index].glassHeight + (minds[index].glassTargetHeight - minds[index].glassHeight) * t
            if t >= 1 {
                minds[index].glassStage = .grazing
                minds[index].phaseAge = 0
                minds[index].phaseLimit = minds[index].rng.range(
                    motion.glassGrazeDuration.lowerBound,
                    motion.glassGrazeDuration.upperBound
                )
            }
            return glassPose(
                wall: wall,
                along: minds[index].glassAlong,
                y: y,
                heading: alongWallHeading(wall),
                pose: pose,
                surface: surface,
                phase: .glassVisit
            )
        case .grazing:
            let drift = minds[index].rng.signed(0.12) * deltaTime
            minds[index].glassAlong += drift
            minds[index].headingRadians += minds[index].rng.signed(0.2) * deltaTime
            let alongHeading = SurfaceVec3(
                x: wall == .front || wall == .back ? 1 : 0,
                y: 0.15,
                z: wall == .left || wall == .right ? 1 : 0
            )
            let grazed = glassPose(
                wall: wall,
                along: minds[index].glassAlong,
                y: minds[index].glassTargetHeight,
                heading: alongHeading,
                pose: pose,
                surface: surface,
                phase: .glassVisit
            )
            if minds[index].phaseAge >= minds[index].phaseLimit {
                minds[index].glassStage = .descending
                minds[index].phaseAge = 0
                minds[index].glassHeight = grazed.y
            }
            return grazed
        case .descending:
            let t = min(1, minds[index].phaseAge / motion.glassDescendDuration)
            let floorY = surface.floorHeight(
                x: wall == .left || wall == .right ? surface.glassX(wall) : minds[index].glassAlong,
                z: wall == .front || wall == .back ? surface.glassZ(wall) : minds[index].glassAlong
            )
            let y = minds[index].glassHeight + (floorY - minds[index].glassHeight) * t
            if t >= 1 {
                minds[index].glassStage = .dismounting
                minds[index].phaseAge = 0
                let wallPoint = wallPoint(wall: wall, along: minds[index].glassAlong, surface: surface)
                minds[index].glassApproachX = wallPoint.x
                minds[index].glassApproachZ = wallPoint.z
            }
            return glassPose(
                wall: wall,
                along: minds[index].glassAlong,
                y: y,
                heading: alongWallHeading(wall),
                pose: pose,
                surface: surface,
                phase: .glassVisit
            )
        case .dismounting:
            let t = min(1, minds[index].phaseAge / 0.80)
            let land = landPoint(wall: wall, along: minds[index].glassAlong, surface: surface)
            let x = minds[index].glassApproachX + (land.x - minds[index].glassApproachX) * t
            let z = minds[index].glassApproachZ + (land.z - minds[index].glassApproachZ) * t
            let sample = surface.floorSample(x: x, z: z)
            var landed = glassPose(
                wall: wall,
                along: minds[index].glassAlong,
                y: sample.point.y,
                heading: alongWallHeading(wall),
                pose: pose,
                surface: surface,
                phase: .glassVisit
            )
            landed.x = sample.point.x
            landed.z = sample.point.z
            landed.surface = sample.surface
            landed.antennaTwitch = pose.antennaTwitch
            landed.antennaSwaySpeed = pose.antennaSwaySpeed
            landed.legPhase = pose.legPhase
            if t >= 1 {
                minds[index].headingRadians = headingAwayFromWall(wall)
                beginIdle(index: index, pose: &landed)
            }
            return landed
        }
    }

    private mutating func walkTowardWall(
        _ pose: ShrimpPose,
        index: Int,
        deltaTime: Double,
        surface: AquariumSurface,
        wall: GlassWall,
        heading: Double? = nil,
        stepTowardWall: Bool = false
    ) -> ShrimpPose {
        minds[index].headingRadians = heading ?? headingTowardWall(wall)
        let speed = motion.walkSpeedBodyLengths * lengthIn
        let hx: Double
        let hz: Double
        if stepTowardWall {
            switch wall {
            case .right: hx = 1; hz = 0
            case .left: hx = -1; hz = 0
            case .front: hx = 0; hz = 1
            case .back: hx = 0; hz = -1
            }
        } else {
            hx = sin(minds[index].headingRadians)
            hz = cos(minds[index].headingRadians)
        }
        let x = pose.x + hx * speed * deltaTime
        let z = pose.z + hz * speed * deltaTime
        let sample = surface.floorSample(x: x, z: z)
        return Self.makePose(
            feet: sample.point,
            headingRadians: minds[index].headingRadians,
            surface: surface,
            phase: .glassVisit,
            spec: spec,
            antennaTwitch: pose.antennaTwitch,
            antennaSwaySpeed: pose.antennaSwaySpeed,
            legPhase: pose.legPhase,
            tailCurl: 0
        )
    }

    private mutating func advanceFlick(
        _ pose: ShrimpPose,
        index: Int,
        deltaTime: Double,
        surface: AquariumSurface
    ) -> ShrimpPose {
        var next = pose
        next.tailCurl = min(1, minds[index].phaseAge / motion.flickDuration)
        let remaining = max(0, minds[index].flickDistance - minds[index].flickTraveled)
        let speed = minds[index].flickDistance / motion.flickDuration
        let step = min(remaining, speed * deltaTime)
        minds[index].flickTraveled += step
        let backX = -sin(minds[index].headingRadians)
        let backZ = -cos(minds[index].headingRadians)

        if pose.surface.isGlass, let wall = pose.surface.glassWall {
            minds[index].glassHeight = max(surface.gravelY, pose.y - step)
            next = glassPose(
                wall: wall,
                along: surface.alongWall(wall, x: pose.x, z: pose.z),
                y: minds[index].glassHeight,
                heading: pose.heading,
                pose: pose,
                surface: surface,
                phase: .flicking
            )
            next.tailCurl = pose.tailCurl
        } else {
            let x = pose.x + backX * step
            let z = pose.z + backZ * step
            let sample = surface.floorSample(x: x, z: z)
            next = Self.makePose(
                feet: sample.point,
                headingRadians: minds[index].headingRadians,
                surface: surface,
                phase: .flicking,
                spec: spec,
                antennaTwitch: pose.antennaTwitch,
                antennaSwaySpeed: pose.antennaSwaySpeed,
                legPhase: pose.legPhase,
                tailCurl: next.tailCurl
            )
        }

        if minds[index].phaseAge >= motion.flickDuration || minds[index].flickTraveled >= minds[index].flickDistance - 1e-9 {
            next.phase = .settling
            next.tailCurl = 0
            minds[index].phaseAge = 0
            minds[index].phaseLimit = minds[index].rng.range(
                motion.settleDuration.lowerBound,
                motion.settleDuration.upperBound
            )
        }
        return next
    }

    private func stickToCurrentSurface(_ pose: ShrimpPose, mind: ShrimpMind, surface: AquariumSurface) -> ShrimpPose {
        if pose.surface.isGlass, let wall = pose.surface.glassWall {
            return glassPose(
                wall: wall,
                along: surface.alongWall(wall, x: pose.x, z: pose.z),
                y: pose.y,
                heading: pose.heading,
                pose: pose,
                surface: surface,
                phase: pose.phase
            )
        }
        let sample = surface.floorSample(x: pose.x, z: pose.z)
        return Self.makePose(
            feet: sample.point,
            headingRadians: mind.headingRadians,
            surface: surface,
            phase: pose.phase,
            spec: spec,
            antennaTwitch: pose.antennaTwitch,
            antennaSwaySpeed: pose.antennaSwaySpeed,
            legPhase: pose.legPhase,
            tailCurl: pose.tailCurl
        )
    }

    private func glassPose(
        wall: GlassWall,
        along: Double,
        y: Double,
        heading: SurfaceVec3,
        pose: ShrimpPose,
        surface: AquariumSurface,
        phase: CrawlPhase
    ) -> ShrimpPose {
        let clampedY = min(max(y, surface.gravelY), surface.innerMaxY - lengthIn * 0.2)
        let sample = surface.glassSample(wall: wall, along: along, y: clampedY)
        var next = pose
        next.x = sample.point.x
        next.y = sample.point.y
        next.z = sample.point.z
        next.normalX = sample.normal.x
        next.normalY = sample.normal.y
        next.normalZ = sample.normal.z
        next.surface = .glass(wall)
        next.phase = phase
        let up = sample.normal
        var forward = heading - up * heading.dot(up)
        if forward.length < 1e-8 {
            forward = SurfaceVec3(x: 0, y: 1, z: 0)
        }
        forward = forward.normalized()
        next.headingX = forward.x
        next.headingY = forward.y
        next.headingZ = forward.z
        return next
    }

    private func feetGap(_ pose: ShrimpPose, surface: AquariumSurface) -> Double {
        if pose.surface.isGlass, let wall = pose.surface.glassWall {
            return abs(surface.distanceToWall(wall, x: pose.x, z: pose.z))
        }
        return abs(pose.y - surface.floorHeight(x: pose.x, z: pose.z))
    }

    private func headingTowardWall(_ wall: GlassWall) -> Double {
        switch wall {
        case .right: return .pi / 2
        case .left: return -.pi / 2
        case .front: return 0
        case .back: return .pi
        }
    }

    private func safeGlassY(_ surface: AquariumSurface) -> Double {
        surface.innerMinY + lengthIn * 0.55 + 0.08
    }

    private func alongWallHeading(_ wall: GlassWall) -> SurfaceVec3 {
        switch wall {
        case .left, .right: return SurfaceVec3(x: 0, y: 0, z: 1)
        case .front, .back: return SurfaceVec3(x: 1, y: 0, z: 0)
        }
    }

    private func headingAlongWall(_ wall: GlassWall) -> Double {
        switch wall {
        case .left, .right: return 0
        case .front, .back: return .pi / 2
        }
    }

    private func wallPoint(wall: GlassWall, along: Double, surface: AquariumSurface) -> SurfaceVec3 {
        switch wall {
        case .left, .right:
            return SurfaceVec3(x: surface.glassX(wall), y: surface.gravelY, z: along)
        case .front, .back:
            return SurfaceVec3(x: along, y: surface.gravelY, z: surface.glassZ(wall))
        }
    }

    private func landPoint(wall: GlassWall, along: Double, surface: AquariumSurface) -> SurfaceVec3 {
        let inset = lengthIn * 0.95
        switch wall {
        case .right:
            return SurfaceVec3(x: surface.innerHalfLength - inset, y: surface.gravelY, z: along)
        case .left:
            return SurfaceVec3(x: -surface.innerHalfLength + inset, y: surface.gravelY, z: along)
        case .front:
            return SurfaceVec3(x: along, y: surface.gravelY, z: surface.innerHalfWidth - inset)
        case .back:
            return SurfaceVec3(x: along, y: surface.gravelY, z: -surface.innerHalfWidth + inset)
        }
    }

    private func headingAwayFromWall(_ wall: GlassWall) -> Double {
        headingTowardWall(wall) + .pi
    }

    private func blendHeading(_ current: Double, toward: Double, amount: Double) -> Double {
        var delta = toward - current
        while delta > .pi { delta -= .pi * 2 }
        while delta < -.pi { delta += .pi * 2 }
        return current + delta * amount
    }

    private static func makePose(
        feet: SurfaceVec3,
        headingRadians: Double,
        surface: AquariumSurface,
        phase: CrawlPhase,
        spec: ShrimpBodySpec,
        antennaTwitch: Double = 0,
        antennaSwaySpeed: Double = 5,
        legPhase: Double = 0,
        tailCurl: Double = 0
    ) -> ShrimpPose {
        let sample = surface.floorSample(x: feet.x, z: feet.z)
        let heading = SurfaceVec3(x: sin(headingRadians), y: 0, z: cos(headingRadians))
        let up = sample.normal
        var forward = heading - up * heading.dot(up)
        if forward.length < 1e-8 {
            forward = SurfaceVec3(x: 0, y: 0, z: 1)
        }
        forward = forward.normalized()
        _ = spec
        return ShrimpPose(
            x: sample.point.x,
            y: sample.point.y,
            z: sample.point.z,
            headingRadians: headingRadians,
            headingX: forward.x,
            headingY: forward.y,
            headingZ: forward.z,
            normalX: up.x,
            normalY: up.y,
            normalZ: up.z,
            surface: sample.surface,
            phase: phase,
            antennaTwitch: antennaTwitch,
            antennaSwaySpeed: antennaSwaySpeed,
            legPhase: legPhase,
            tailCurl: tailCurl
        )
    }

    private static func contain(
        _ pose: ShrimpPose,
        surface: AquariumSurface,
        spec: ShrimpBodySpec,
        motion: ShrimpMotion
    ) -> ShrimpPose {
        var next = pose
        for _ in 0..<32 {
            let parts = ShrimpGeometry.worldParts(
                spec: spec,
                feet: next.feet,
                normal: next.normal,
                heading: next.heading
            )
            var dx = 0.0
            var dy = 0.0
            var dz = 0.0
            let glassWall = next.surface.glassWall
            for point in parts {
                if glassWall != .right, glassWall != .left {
                    if point.x > surface.innerHalfLength {
                        dx = min(dx, surface.innerHalfLength - point.x)
                    }
                    if point.x < -surface.innerHalfLength {
                        dx = max(dx, -surface.innerHalfLength - point.x)
                    }
                }
                if glassWall != .front, glassWall != .back {
                    if point.z > surface.innerHalfWidth {
                        dz = min(dz, surface.innerHalfWidth - point.z)
                    }
                    if point.z < -surface.innerHalfWidth {
                        dz = max(dz, -surface.innerHalfWidth - point.z)
                    }
                }
                if point.y > surface.innerMaxY {
                    dy = min(dy, surface.innerMaxY - point.y)
                }
                if point.y < surface.innerMinY {
                    dy = max(dy, surface.innerMinY - point.y)
                }
            }
            if abs(dx) < 1e-9, abs(dy) < 1e-9, abs(dz) < 1e-9 {
                break
            }
            dx -= dx == 0 ? 0 : (dx > 0 ? -1e-4 : 1e-4)
            dz -= dz == 0 ? 0 : (dz > 0 ? -1e-4 : 1e-4)
            dy -= dy == 0 ? 0 : (dy > 0 ? -1e-4 : 1e-4)
            if let wall = glassWall {
                switch wall {
                case .left, .right:
                    next.z += dz
                    next.y += dy
                    next.x = surface.glassX(wall)
                case .front, .back:
                    next.x += dx
                    next.y += dy
                    next.z = surface.glassZ(wall)
                }
                next.surface = .glass(wall)
            } else {
                next.x += dx
                next.z += dz
                let sample = surface.floorSample(x: next.x, z: next.z)
                next.y = sample.point.y
                next.normalX = sample.normal.x
                next.normalY = sample.normal.y
                next.normalZ = sample.normal.z
                next.surface = sample.surface
                let up = sample.normal
                var forward = SurfaceVec3(
                    x: sin(next.headingRadians),
                    y: 0,
                    z: cos(next.headingRadians)
                )
                forward = forward - up * forward.dot(up)
                if forward.length < 1e-8 {
                    forward = SurfaceVec3(x: 0, y: 0, z: 1) - up * up.z
                }
                forward = forward.normalized()
                next.headingX = forward.x
                next.headingY = forward.y
                next.headingZ = forward.z
            }
        }
        _ = motion
        let leftover = ShrimpGeometry.worldParts(
            spec: spec,
            feet: next.feet,
            normal: next.normal,
            heading: next.heading
        ).map { surface.penetration($0) }.max() ?? 0
        var remaining = leftover
        var attempts = 0
        while remaining > 1e-6, attempts < 12 {
            attempts += 1
            if let wall = next.surface.glassWall {
                next.y = min(max(next.y, surface.innerMinY + spec.lengthIn * 0.25), surface.innerMaxY - spec.lengthIn * 0.25)
                switch wall {
                case .left, .right:
                    next.z *= 0.97
                    next.x = surface.glassX(wall)
                case .front, .back:
                    next.x *= 0.97
                    next.z = surface.glassZ(wall)
                }
            } else {
                next.x *= 0.97
                next.z *= 0.97
                let sample = surface.floorSample(x: next.x, z: next.z)
                next.y = sample.point.y
                next.normalX = sample.normal.x
                next.normalY = sample.normal.y
                next.normalZ = sample.normal.z
                next.surface = sample.surface
            }
            remaining = ShrimpGeometry.worldParts(
                spec: spec,
                feet: next.feet,
                normal: next.normal,
                heading: next.heading
            ).map { surface.penetration($0) }.max() ?? 0
        }
        return next
    }

    private static func spreadStarts(
        count: Int,
        surface: AquariumSurface,
        spec: ShrimpBodySpec,
        minSpacing: Double,
        rng: inout SplitMix64
    ) -> [SurfaceVec3] {
        guard count > 0 else { return [] }
        let golden = Double.pi * (3 - sqrt(5))
        var points: [SurfaceVec3] = []
        let margin = spec.lengthIn * 0.7
        let maxX = surface.innerHalfLength - margin
        let maxZ = surface.innerHalfWidth - margin
        for index in 0..<count {
            var placed = false
            for attempt in 0..<80 {
                let radius = 0.55 * sqrt(Double(index) + 0.35) + Double(attempt) * 0.12
                let angle = Double(index) * golden + Double(attempt) * 0.37 + rng.signed(0.05)
                var x = radius * cos(angle)
                var z = radius * sin(angle) * 0.48
                x = min(max(x, -maxX), maxX)
                z = min(max(z, -maxZ), maxZ)
                let candidate = surface.floorSample(x: x, z: z).point
                let farEnough = points.allSatisfy { other in
                    let dx = candidate.x - other.x
                    let dz = candidate.z - other.z
                    return (dx * dx + dz * dz).squareRoot() >= minSpacing
                }
                if farEnough {
                    points.append(candidate)
                    placed = true
                    break
                }
            }
            if !placed {
                let x = min(max(Double((index % 6) - 3) * minSpacing, -maxX), maxX)
                let z = min(max(Double((index / 6) % 4 - 1) * minSpacing, -maxZ), maxZ)
                points.append(surface.floorSample(x: x, z: z).point)
            }
        }
        return points
    }
}
