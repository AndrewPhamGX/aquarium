import Foundation

public enum CrawlPhase: String, Equatable, Sendable {
    case idlePicking
    case walking
    case glassVisit
    case flicking
    case drifting
    case settling
    case paused
}

public struct ShrimpPose: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double
    public var headingRadians: Double
    public var upX: Double
    public var upY: Double
    public var upZ: Double
    public var forwardX: Double
    public var forwardY: Double
    public var forwardZ: Double
    public var surface: CrawlSurface
    public var phase: CrawlPhase
    public var antennaAngle: Double
    public var legPhase: Double
    public var tailCurl: Double
    public var qx: Double
    public var qy: Double
    public var qz: Double
    public var qw: Double

    public var feet: SurfaceVec3 { SurfaceVec3(x: x, y: y, z: z) }
    public var up: SurfaceVec3 { SurfaceVec3(x: upX, y: upY, z: upZ) }
    public var forward: SurfaceVec3 { SurfaceVec3(x: forwardX, y: forwardY, z: forwardZ) }
    public var orientation: ShrimpQuat { ShrimpQuat(x: qx, y: qy, z: qz, w: qw) }
}

private struct ShrimpMind: Sendable {
    var rng: SplitMix64
    var phaseAge: Double
    var phaseLimit: Double
    var heading: Double
    var antennaPhase: Double
    var visitWall: GlassWall
    var visitStart: SurfaceVec3
    var visitGraze: Double
    var visitStartQ: ShrimpQuat
    var flickDistance: Double
    var flickHeading: Double
    var flickOrigin: SurfaceVec3
}

public struct ShrimpColony: Sendable {
    public private(set) var poses: [ShrimpPose]
    public var moss: MossClump?
    public var locomotion: Locomotion
    public var lengthIn: Double
    public var look: ShrimpLook
    public var motion: ShrimpMotion
    public let seed: UInt64

    private var minds: [ShrimpMind]
    private var accumulator: Double
    private let tank: Tank

    public init(
        count: Int,
        tank: Tank,
        lengthIn: Double,
        locomotion: Locomotion,
        moss: MossClump?,
        seed: UInt64,
        look: ShrimpLook? = nil,
        motion: ShrimpMotion = .standard
    ) {
        self.tank = tank
        self.lengthIn = lengthIn
        self.locomotion = locomotion
        self.moss = moss
        self.seed = seed
        self.motion = motion
        self.look = look ?? ShrimpLookCatalog.cherryLook(lengthIn: lengthIn)
        self.poses = []
        self.minds = []
        self.accumulator = 0

        var colonyRNG = SplitMix64(seed: seed)
        let surface = AquariumSurface(tank: tank, moss: moss)
        let starts = Self.spreadStarts(count: count, surface: surface, lengthIn: lengthIn, spacing: motion.minStartSpacing, rng: &colonyRNG)
        for index in 0..<count {
            var rng = SplitMix64(seed: seed &+ UInt64(index &+ 1) &* 0x9E37_79B9_7F4A_7C15)
            let heading = rng.range(0, .pi * 2)
            let mind = ShrimpMind(
                rng: rng,
                phaseAge: 0,
                phaseLimit: rng.range(motion.idleDuration.lowerBound, motion.idleDuration.upperBound),
                heading: heading,
                antennaPhase: rng.range(0, .pi * 2),
                visitWall: .right,
                visitStart: starts[index],
                visitGraze: surface.gravelY + 1.8,
                visitStartQ: .identity,
                flickDistance: 0,
                flickHeading: heading,
                flickOrigin: starts[index]
            )
            let phase: CrawlPhase = locomotion == .crawl ? .idlePicking : .paused
            poses.append(Self.floorPose(
                feet: starts[index],
                heading: heading,
                surface: surface,
                phase: phase,
                body: body(mind: mind, tailCurl: 0),
                antennaAngle: 0,
                legPhase: 0,
                tailCurl: 0
            ))
            minds.append(mind)
        }
    }

    public mutating func step(deltaTime: Double) {
        guard deltaTime.isFinite, deltaTime > 0 else { return }
        accumulator += deltaTime
        var steps = 0
        while accumulator + 1e-12 >= motion.fixedDt, steps < motion.maxSubsteps {
            for index in poses.indices {
                advance(index: index, dt: motion.fixedDt)
            }
            accumulator -= motion.fixedDt
            steps += 1
        }
        if steps == motion.maxSubsteps {
            accumulator = 0
        }
    }

    public mutating func setMoss(_ moss: MossClump?) {
        self.moss = moss
        let surface = surfaceModel()
        for index in poses.indices where !poses[index].surface.isGlass {
            poses[index] = Self.floorPose(
                feet: poses[index].feet,
                heading: minds[index].heading,
                surface: surface,
                phase: poses[index].phase,
                body: body(mind: minds[index], tailCurl: poses[index].tailCurl),
                antennaAngle: poses[index].antennaAngle,
                legPhase: poses[index].legPhase,
                tailCurl: poses[index].tailCurl
            )
        }
    }

    public func surfaceModel() -> AquariumSurface {
        AquariumSurface(tank: tank, moss: moss)
    }

    public func body(for pose: ShrimpPose) -> ShrimpBody {
        ShrimpBody.make(look: look, lengthIn: lengthIn, antennaAngle: pose.antennaAngle, tailCurl: pose.tailCurl)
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

    private func body(mind: ShrimpMind, tailCurl: Double) -> ShrimpBody {
        ShrimpBody.make(
            look: look,
            lengthIn: lengthIn,
            antennaAngle: sin(mind.antennaPhase) * 0.18,
            tailCurl: tailCurl
        )
    }

    private mutating func advance(index: Int, dt: Double) {
        minds[index].phaseAge += dt
        let sway = poses[index].phase == .walking || poses[index].phase == .glassVisit ? 12.0 : 4.0
        minds[index].antennaPhase += dt * sway
        var pose = poses[index]
        pose.antennaAngle = sin(minds[index].antennaPhase) * 0.18
        pose.legPhase += dt * (pose.phase == .walking ? 10 : 3)

        guard locomotion == .crawl else {
            pose.phase = .paused
            poses[index] = pose
            return
        }

        let surface = surfaceModel()
        switch pose.phase {
        case .idlePicking, .settling, .paused:
            pose.tailCurl = 0
            let previousOrientation = pose.orientation
            pose = Self.floorPose(
                feet: pose.feet,
                heading: minds[index].heading,
                surface: surface,
                phase: pose.phase,
                body: body(mind: minds[index], tailCurl: 0),
                antennaAngle: pose.antennaAngle,
                legPhase: pose.legPhase,
                tailCurl: 0
            )
            let turn = previousOrientation.angle(to: pose.orientation)
            if turn > 10 * .pi / 180 {
                let blended = ShrimpQuat.slerp(previousOrientation, pose.orientation, t: (10 * .pi / 180) / turn)
                let up = blended.rotate(SurfaceVec3(x: 0, y: 1, z: 0))
                let forward = blended.rotate(SurfaceVec3(x: 0, y: 0, z: 1))
                pose.upX = up.x
                pose.upY = up.y
                pose.upZ = up.z
                pose.forwardX = forward.x
                pose.forwardY = forward.y
                pose.forwardZ = forward.z
                pose.qx = blended.x
                pose.qy = blended.y
                pose.qz = blended.z
                pose.qw = blended.w
            }
            if minds[index].phaseAge >= minds[index].phaseLimit {
                chooseNext(index: index, pose: &pose, surface: surface)
            }
        case .walking:
            pose = walk(pose, index: index, dt: dt, surface: surface)
            if minds[index].phaseAge >= minds[index].phaseLimit {
                begin(.idlePicking, index: index, pose: &pose)
            }
        case .glassVisit:
            pose = visit(pose, index: index, surface: surface)
            if pose.phase == .idlePicking {
                minds[index].heading = pose.headingRadians
                minds[index].phaseAge = 0
                minds[index].phaseLimit = minds[index].rng.range(
                    motion.idleDuration.lowerBound,
                    motion.idleDuration.upperBound
                )
            }
        case .flicking:
            pose = flick(pose, index: index, dt: dt, surface: surface)
        case .drifting:
            pose = drift(pose, index: index, surface: surface)
        }
        poses[index] = pose
    }

    private mutating func chooseNext(index: Int, pose: inout ShrimpPose, surface: AquariumSurface) {
        if pose.phase == .settling {
            begin(.walking, index: index, pose: &pose)
            return
        }
        let roll = minds[index].rng.unit()
        if roll < motion.idleWeight {
            begin(.idlePicking, index: index, pose: &pose)
        } else if roll < motion.idleWeight + motion.walkWeight {
            begin(.walking, index: index, pose: &pose)
        } else if roll < motion.idleWeight + motion.walkWeight + motion.glassWeight {
            beginVisit(index: index, pose: &pose, surface: surface)
        } else if beginFlick(index: index, pose: pose, surface: surface) {
            pose.phase = .flicking
        } else {
            begin(.idlePicking, index: index, pose: &pose)
        }
    }

    private mutating func begin(_ phase: CrawlPhase, index: Int, pose: inout ShrimpPose) {
        pose.phase = phase
        minds[index].phaseAge = 0
        switch phase {
        case .idlePicking:
            minds[index].phaseLimit = minds[index].rng.range(motion.idleDuration.lowerBound, motion.idleDuration.upperBound)
        case .walking:
            minds[index].phaseLimit = minds[index].rng.range(motion.walkDuration.lowerBound, motion.walkDuration.upperBound)
            minds[index].heading = minds[index].heading
        case .settling:
            minds[index].phaseLimit = minds[index].rng.range(motion.settleDuration.lowerBound, motion.settleDuration.upperBound)
        case .drifting:
            minds[index].phaseLimit = minds[index].rng.range(motion.driftDuration.lowerBound, motion.driftDuration.upperBound)
        default:
            minds[index].phaseLimit = motion.maxDuration(for: phase)
        }
        pose.headingRadians = minds[index].heading
    }

    private mutating func beginVisit(index: Int, pose: inout ShrimpPose, surface: AquariumSurface) {
        let wall = surface.nearestWall(x: pose.x, z: pose.z).wall
        pose.phase = .glassVisit
        minds[index].phaseAge = 0
        let clearance = lengthIn * 1.4
        let distance = max(0, surface.nearestWall(x: pose.x, z: pose.z).distance - clearance)
        minds[index].phaseLimit = motion.glassVisitDuration + 0.45 + distance / max(0.05, motion.walkSpeedBodyLengths * lengthIn)
        minds[index].visitWall = wall
        minds[index].visitStart = pose.feet
        minds[index].visitStartQ = pose.orientation
        minds[index].visitGraze = surface.gravelY + minds[index].rng.range(
            motion.glassGrazeHeight.lowerBound,
            motion.glassGrazeHeight.upperBound
        )
    }

    private mutating func beginFlick(index: Int, pose: ShrimpPose, surface: AquariumSurface) -> Bool {
        let distance = lengthIn * minds[index].rng.range(
            motion.flickBodyLengths.lowerBound,
            motion.flickBodyLengths.upperBound
        )
        let back = minds[index].heading + .pi
        let target = SurfaceVec3(
            x: pose.x + sin(back) * distance,
            y: pose.y,
            z: pose.z + cos(back) * distance
        )
        let body = body(mind: minds[index], tailCurl: 1)
        guard Self.fits(feet: target, heading: minds[index].heading, surface: surface, body: body) else {
            return false
        }
        minds[index].phaseAge = 0
        minds[index].phaseLimit = motion.flickDuration
        minds[index].flickDistance = distance
        minds[index].flickHeading = minds[index].heading
        minds[index].flickOrigin = pose.feet
        return true
    }

    private mutating func walk(_ pose: ShrimpPose, index: Int, dt: Double, surface: AquariumSurface) -> ShrimpPose {
        var desired = minds[index].heading + minds[index].rng.signed(0.2) * dt
        let nearest = surface.nearestWall(x: pose.x, z: pose.z)
        if nearest.distance < lengthIn * 1.6 {
            desired = Self.blend(desired, toward: Self.away(nearest.wall), amount: 0.04)
        }
        minds[index].heading = Self.turn(minds[index].heading, toward: desired, maxStep: 10 * .pi / 180)
        let speed = motion.walkSpeedBodyLengths * lengthIn
        let next = SurfaceVec3(
            x: pose.x + sin(minds[index].heading) * speed * dt,
            y: pose.y,
            z: pose.z + cos(minds[index].heading) * speed * dt
        )
        return Self.floorPose(
            feet: next,
            heading: minds[index].heading,
            surface: surface,
            phase: .walking,
            body: body(mind: minds[index], tailCurl: 0),
            antennaAngle: pose.antennaAngle,
            legPhase: pose.legPhase,
            tailCurl: 0
        )
    }

    private func visit(_ pose: ShrimpPose, index: Int, surface: AquariumSurface) -> ShrimpPose {
        let wall = minds[index].visitWall
        let start = minds[index].visitStart
        let graze = minds[index].visitGraze
        let along = surface.alongWall(wall, x: start.x, z: start.z)
        let base = Self.wallPoint(wall: wall, along: along, y: surface.gravelY, surface: surface)
        let top = Self.wallPoint(wall: wall, along: along, y: graze, surface: surface)
        let land = Self.inward(wall: wall, along: along, distance: lengthIn * 0.9, surface: surface)

        let feet: SurfaceVec3
        let orientation: ShrimpQuat
        let onGlass: Bool
        let floorQ = ShrimpQuat.frame(up: SurfaceVec3(x: 0, y: 1, z: 0), forward: Self.forward(heading: Self.toward(wall)))
        let alongQ = ShrimpQuat.frame(up: SurfaceVec3(x: 0, y: 1, z: 0), forward: Self.along(wall))
        let climbQ = ShrimpQuat.frame(up: surface.glassNormal(wall), forward: SurfaceVec3(x: 0, y: 1, z: 0))
        let grazeQ = ShrimpQuat.frame(up: surface.glassNormal(wall), forward: Self.along(wall))
        let descendQ = ShrimpQuat.frame(up: surface.glassNormal(wall), forward: SurfaceVec3(x: 0, y: -1, z: 0))
        let landQ = ShrimpQuat.frame(up: SurfaceVec3(x: 0, y: 1, z: 0), forward: Self.forward(heading: Self.away(wall)))
        let bodyNow = body(mind: minds[index], tailCurl: 0)
        let approachClearance = max(
            Self.extentTowardWall(wall: wall, orientation: floorQ, body: bodyNow),
            Self.extentTowardWall(wall: wall, orientation: alongQ, body: bodyNow)
        ) + 0.08
        let approach = Self.inward(wall: wall, along: along, distance: approachClearance, surface: surface)
        let approachDistance = start.distance(to: approach)
        let approachTime = max(0.2, approachDistance / max(0.05, motion.walkSpeedBodyLengths * lengthIn))
        let climbU = min(1, max(0, (minds[index].phaseAge - approachTime - 0.45) / motion.glassVisitDuration))
        let startQ = minds[index].visitStartQ
        if minds[index].phaseAge < 0.45 {
            feet = start
            orientation = ShrimpQuat.slerp(startQ, floorQ, t: Self.smooth(minds[index].phaseAge / 0.45))
            onGlass = false
        } else if minds[index].phaseAge < 0.45 + approachTime {
            let t = Self.smooth((minds[index].phaseAge - 0.45) / approachTime)
            feet = Self.lerp(start, approach, t)
            orientation = floorQ
            onGlass = false
        } else if climbU < 0.12 {
            feet = approach
            orientation = ShrimpQuat.slerp(floorQ, alongQ, t: Self.smooth(climbU / 0.12))
            onGlass = false
        } else if climbU < 0.28 {
            let t = Self.smooth((climbU - 0.12) / 0.16)
            feet = approach
            orientation = ShrimpQuat.slerp(alongQ, climbQ, t: t)
            onGlass = false
        } else if climbU < 0.46 {
            let t = Self.smooth((climbU - 0.28) / 0.18)
            feet = Self.lerp(approach, base, t)
            orientation = climbQ
            onGlass = true
        } else if climbU < 0.62 {
            feet = Self.lerp(base, top, Self.smooth((climbU - 0.46) / 0.28))
            orientation = climbQ
            onGlass = true
        } else if climbU < 0.70 {
            feet = top
            orientation = ShrimpQuat.slerp(climbQ, grazeQ, t: Self.smooth((climbU - 0.58) / 0.12))
            onGlass = true
        } else if climbU < 0.86 {
            let t = Self.smooth((climbU - 0.70) / 0.16)
            feet = Self.lerp(top, base, t)
            orientation = ShrimpQuat.slerp(grazeQ, descendQ, t: min(1, t * 2))
            onGlass = true
        } else {
            let t = Self.smooth((climbU - 0.86) / 0.14)
            feet = Self.lerp(base, land, t)
            orientation = ShrimpQuat.slerp(descendQ, landQ, t: t)
            onGlass = t < 0.15
        }

        if climbU >= 1 && minds[index].phaseAge >= approachTime + 0.45 {
            return Self.floorPose(
                feet: land,
                heading: Self.away(wall),
                surface: surface,
                phase: .idlePicking,
                body: body(mind: minds[index], tailCurl: 0),
                antennaAngle: pose.antennaAngle,
                legPhase: pose.legPhase,
                tailCurl: 0
            )
        }

        let up = orientation.rotate(SurfaceVec3(x: 0, y: 1, z: 0))
        let forward = orientation.rotate(SurfaceVec3(x: 0, y: 0, z: 1))
        var next = pose
        next.qx = orientation.x
        next.qy = orientation.y
        next.qz = orientation.z
        next.qw = orientation.w
        next.x = feet.x
        next.y = max(feet.y, surface.innerMinY + lengthIn * 0.15)
        next.z = feet.z
        next.upX = up.x
        next.upY = up.y
        next.upZ = up.z
        next.forwardX = forward.x
        next.forwardY = forward.y
        next.forwardZ = forward.z
        next.surface = onGlass ? .glass(wall) : surface.floorSurface(x: feet.x, z: feet.z)
        next.phase = .glassVisit
        next.headingRadians = minds[index].heading
        next.tailCurl = 0
        if !onGlass {
            let clamped = Self.clampFloor(
                feet: next.feet,
                orientation: next.orientation,
                surface: surface,
                body: body(mind: minds[index], tailCurl: 0)
            )
            next.x = clamped.x
            next.z = clamped.z
            next.y = surface.floorHeight(x: next.x, z: next.z)
        }
        let lowest = body(mind: minds[index], tailCurl: 0).lowestPoint(feet: next.feet, orientation: next.orientation)
        let floor = surface.floorHeight(x: next.x, z: next.z)
        if lowest < floor {
            next.y += floor - lowest
        }
        return next
    }

    private static func extentTowardWall(wall: GlassWall, orientation: ShrimpQuat, body: ShrimpBody) -> Double {
        let points = body.worldPoints(feet: SurfaceVec3(x: 0, y: 0, z: 0), orientation: orientation)
        switch wall {
        case .right: return points.map(\.x).max() ?? 0
        case .left: return -(points.map(\.x).min() ?? 0)
        case .front: return points.map(\.z).max() ?? 0
        case .back: return -(points.map(\.z).min() ?? 0)
        }
    }

    private mutating func flick(_ pose: ShrimpPose, index: Int, dt: Double, surface: AquariumSurface) -> ShrimpPose {
        let t = min(1, minds[index].phaseAge / motion.flickDuration)
        let back = minds[index].flickHeading + .pi
        let traveled = minds[index].flickDistance * t
        let lift = sin(t * .pi) * lengthIn * motion.flickLiftBodyLengths
        var next = pose
        next.x = minds[index].flickOrigin.x + sin(back) * traveled
        next.z = minds[index].flickOrigin.z + cos(back) * traveled
        next.y = minds[index].flickOrigin.y + lift
        next.phase = .flicking
        next.tailCurl = t
        next.headingRadians = minds[index].flickHeading
        if t >= 1 {
            next.phase = .drifting
            minds[index].phaseAge = 0
            minds[index].phaseLimit = minds[index].rng.range(motion.driftDuration.lowerBound, motion.driftDuration.upperBound)
            minds[index].flickOrigin = next.feet
        }
        _ = surface
        _ = dt
        return next
    }

    private mutating func drift(_ pose: ShrimpPose, index: Int, surface: AquariumSurface) -> ShrimpPose {
        let t = min(1, minds[index].phaseAge / minds[index].phaseLimit)
        let floor = surface.floorSample(x: pose.x, z: pose.z)
        var next = pose
        next.y = minds[index].flickOrigin.y + (floor.point.y - minds[index].flickOrigin.y) * Self.smooth(t)
        next.tailCurl = 1 - t
        next.phase = .drifting
        if t >= 1 {
            var settled = Self.floorPose(
                feet: floor.point,
                heading: minds[index].flickHeading,
                surface: surface,
                phase: .settling,
                body: body(mind: minds[index], tailCurl: 0),
                antennaAngle: pose.antennaAngle,
                legPhase: pose.legPhase,
                tailCurl: 0
            )
            settled.upX = pose.upX
            settled.upY = pose.upY
            settled.upZ = pose.upZ
            settled.forwardX = pose.forwardX
            settled.forwardY = pose.forwardY
            settled.forwardZ = pose.forwardZ
            settled.qx = pose.qx
            settled.qy = pose.qy
            settled.qz = pose.qz
            settled.qw = pose.qw
            begin(.settling, index: index, pose: &settled)
            return settled
        }
        return next
    }

    private static func floorPose(
        feet: SurfaceVec3,
        heading: Double,
        surface: AquariumSurface,
        phase: CrawlPhase,
        body: ShrimpBody,
        antennaAngle: Double,
        legPhase: Double,
        tailCurl: Double
    ) -> ShrimpPose {
        var sample = surface.floorSample(x: feet.x, z: feet.z)
        let forward = Self.forward(heading: heading)
        var orientation = ShrimpQuat.frame(up: sample.normal, forward: forward)
        var placed = sample.point
        placed = clampFloor(feet: placed, orientation: orientation, surface: surface, body: body)
        sample = surface.floorSample(x: placed.x, z: placed.z)
        placed.y = sample.point.y
        orientation = ShrimpQuat.frame(up: sample.normal, forward: forward)
        let up = sample.normal
        var tangent = forward - up * forward.dot(up)
        if tangent.length < 1e-8 { tangent = SurfaceVec3(x: 0, y: 0, z: 1) }
        tangent = tangent.normalized()
        return ShrimpPose(
            x: placed.x,
            y: placed.y,
            z: placed.z,
            headingRadians: heading,
            upX: up.x, upY: up.y, upZ: up.z,
            forwardX: tangent.x, forwardY: tangent.y, forwardZ: tangent.z,
            surface: sample.surface,
            phase: phase,
            antennaAngle: antennaAngle,
            legPhase: legPhase,
            tailCurl: tailCurl,
            qx: orientation.x,
            qy: orientation.y,
            qz: orientation.z,
            qw: orientation.w
        )
    }

    private static func clampFloor(
        feet: SurfaceVec3,
        orientation: ShrimpQuat,
        surface: AquariumSurface,
        body: ShrimpBody
    ) -> SurfaceVec3 {
        var next = feet
        let points = body.worldPoints(feet: SurfaceVec3(x: 0, y: 0, z: 0), orientation: orientation)
        let maxX = points.map(\.x).max() ?? 0
        let minX = points.map(\.x).min() ?? 0
        let maxZ = points.map(\.z).max() ?? 0
        let minZ = points.map(\.z).min() ?? 0
        next.x = min(max(next.x, -surface.innerHalfLength - minX), surface.innerHalfLength - maxX)
        next.z = min(max(next.z, -surface.innerHalfWidth - minZ), surface.innerHalfWidth - maxZ)
        return next
    }

    private static func fits(feet: SurfaceVec3, heading: Double, surface: AquariumSurface, body: ShrimpBody) -> Bool {
        let orientation = ShrimpQuat.frame(up: SurfaceVec3(x: 0, y: 1, z: 0), forward: forward(heading: heading))
        return body.worldPoints(feet: feet, orientation: orientation).allSatisfy { surface.penetration($0) <= 1e-6 }
    }

    private static func spreadStarts(
        count: Int,
        surface: AquariumSurface,
        lengthIn: Double,
        spacing: Double,
        rng: inout SplitMix64
    ) -> [SurfaceVec3] {
        let golden = Double.pi * (3 - sqrt(5))
        var points: [SurfaceVec3] = []
        let margin = lengthIn * 0.8
        for index in 0..<count {
            var chosen = surface.floorSample(x: 0, z: 0).point
            for attempt in 0..<60 {
                let radius = 0.5 * sqrt(Double(index) + 0.4) + Double(attempt) * 0.1
                let angle = Double(index) * golden + Double(attempt) * 0.31 + rng.signed(0.02)
                let x = min(max(radius * cos(angle), -surface.innerHalfLength + margin), surface.innerHalfLength - margin)
                let z = min(max(radius * sin(angle) * 0.5, -surface.innerHalfWidth + margin), surface.innerHalfWidth - margin)
                let candidate = surface.floorSample(x: x, z: z).point
                if points.allSatisfy({ hypot($0.x - candidate.x, $0.z - candidate.z) >= spacing }) {
                    chosen = candidate
                    break
                }
            }
            points.append(chosen)
        }
        return points
    }

    private static func approachPoint(wall: GlassWall, along: Double, surface: AquariumSurface, lengthIn: Double) -> SurfaceVec3 {
        inward(wall: wall, along: along, distance: lengthIn * 0.85, surface: surface)
    }

    private static func inward(wall: GlassWall, along: Double, distance: Double, surface: AquariumSurface) -> SurfaceVec3 {
        switch wall {
        case .right: return surface.floorSample(x: surface.innerHalfLength - distance, z: along).point
        case .left: return surface.floorSample(x: -surface.innerHalfLength + distance, z: along).point
        case .front: return surface.floorSample(x: along, z: surface.innerHalfWidth - distance).point
        case .back: return surface.floorSample(x: along, z: -surface.innerHalfWidth + distance).point
        }
    }

    private static func wallPoint(wall: GlassWall, along: Double, y: Double, surface: AquariumSurface) -> SurfaceVec3 {
        surface.glassSample(wall: wall, along: along, y: y).point
    }

    private static func toward(_ wall: GlassWall) -> Double {
        switch wall {
        case .right: return .pi / 2
        case .left: return -.pi / 2
        case .front: return 0
        case .back: return .pi
        }
    }

    private static func away(_ wall: GlassWall) -> Double { toward(wall) + .pi }

    private static func forward(heading: Double) -> SurfaceVec3 {
        SurfaceVec3(x: sin(heading), y: 0, z: cos(heading))
    }

    private static func along(_ wall: GlassWall) -> SurfaceVec3 {
        switch wall {
        case .left, .right: return SurfaceVec3(x: 0, y: 0, z: 1)
        case .front, .back: return SurfaceVec3(x: 1, y: 0, z: 0)
        }
    }

    private static func lerp(_ a: SurfaceVec3, _ b: SurfaceVec3, _ t: Double) -> SurfaceVec3 {
        a + (b - a) * t
    }

    private static func smooth(_ t: Double) -> Double {
        let x = min(1, max(0, t))
        return x * x * (3 - 2 * x)
    }

    private static func turn(_ current: Double, toward: Double, maxStep: Double) -> Double {
        var delta = toward - current
        while delta > .pi { delta -= .pi * 2 }
        while delta < -.pi { delta += .pi * 2 }
        return current + min(maxStep, max(-maxStep, delta))
    }

    private static func blend(_ current: Double, toward: Double, amount: Double) -> Double {
        var delta = toward - current
        while delta > .pi { delta -= .pi * 2 }
        while delta < -.pi { delta += .pi * 2 }
        return current + delta * amount
    }
}

extension ShrimpLookCatalog {
    public static func cherryLook(lengthIn: Double) -> ShrimpLook {
        ShrimpLook(
            lengthIn: lengthIn,
            baseColor: "#D9343A",
            finColor: nil,
            patterns: [],
            segmentCount: 6,
            tailFan: tailFanMedium,
            antennaLength: 0.80,
            translucency: 0.10
        )
    }
}
