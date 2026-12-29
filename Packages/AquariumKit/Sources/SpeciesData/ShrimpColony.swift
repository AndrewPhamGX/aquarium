import Foundation

public enum CrawlPhase: String, Equatable, Sendable {
    case idlePicking
    case walking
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
    var flickCooldown: Double
    var flickDistance: Double
    var flickHeading: Double
    var flickOrigin: SurfaceVec3
    var flickLandQ: ShrimpQuat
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
        let startBody = ShrimpBody.make(look: self.look, lengthIn: lengthIn, antennaAngle: 0, tailCurl: 0)
        let starts = Self.spreadStarts(
            count: count,
            surface: surface,
            lengthIn: lengthIn,
            spacing: motion.minStartSpacing,
            body: startBody,
            rng: &colonyRNG
        )
        for index in 0..<count {
            var rng = SplitMix64(seed: seed &+ UInt64(index &+ 1) &* 0x9E37_79B9_7F4A_7C15)
            let heading = rng.range(0, .pi * 2)
            let mind = ShrimpMind(
                rng: rng,
                phaseAge: 0,
                phaseLimit: rng.range(motion.idleDuration.lowerBound, motion.idleDuration.upperBound),
                heading: heading,
                antennaPhase: rng.range(0, .pi * 2),
                flickCooldown: rng.range(motion.flickInterval.lowerBound, motion.flickInterval.upperBound),
                flickDistance: 0,
                flickHeading: heading,
                flickOrigin: starts[index],
                flickLandQ: .identity
            )
            let phase: CrawlPhase = locomotion == .crawl ? .idlePicking : .paused
            let pose = Self.floorPose(
                feet: starts[index],
                heading: heading,
                surface: surface,
                phase: phase,
                body: body(mind: mind, tailCurl: 0),
                antennaAngle: 0,
                legPhase: 0,
                tailCurl: 0
            )
            poses.append(pose)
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
        for index in poses.indices {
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
        minds[index].flickCooldown -= dt
        let sway = poses[index].phase == .walking ? 12.0 : 4.0
        minds[index].antennaPhase += dt * sway
        var pose = poses[index]
        let previousAntenna = pose.antennaAngle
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
            let previous = pose
            pose = grounded(pose, index: index, surface: surface, phase: pose.phase)
            let blended = Self.blendOrientation(from: previous, toward: pose, maxDegrees: 8)
            if body(mind: minds[index], tailCurl: 0).clearsSurface(surface, feet: blended.feet, orientation: blended.orientation) {
                pose = blended
            }
            if minds[index].phaseAge >= minds[index].phaseLimit {
                chooseNext(index: index, pose: &pose, surface: surface)
            }
        case .walking:
            pose = walk(pose, index: index, dt: dt, surface: surface)
            if minds[index].phaseAge >= minds[index].phaseLimit {
                begin(.idlePicking, index: index, pose: &pose)
            }
        case .flicking:
            pose = flick(pose, index: index)
        case .drifting:
            pose = drift(pose, index: index, surface: surface)
        }
        let drawn = body(for: pose)
        let lifted = pose.phase == .drifting || (pose.phase == .flicking && pose.y > poses[index].y + 0.02)
        if !lifted, !drawn.clearsSurface(surface, feet: pose.feet, orientation: pose.orientation) {
            pose.antennaAngle = previousAntenna
            if !body(for: pose).clearsSurface(surface, feet: pose.feet, orientation: pose.orientation) {
                pose.antennaAngle = poses[index].antennaAngle
            }
        }
        poses[index] = pose
    }

    private mutating func chooseNext(index: Int, pose: inout ShrimpPose, surface: AquariumSurface) {
        if pose.phase == .settling {
            begin(.walking, index: index, pose: &pose)
            return
        }
        if minds[index].flickCooldown <= 0, beginFlick(index: index, pose: pose, surface: surface) {
            pose.phase = .flicking
            minds[index].flickCooldown = minds[index].rng.range(
                motion.flickInterval.lowerBound,
                motion.flickInterval.upperBound
            )
            return
        }
        let roll = minds[index].rng.unit()
        if roll < motion.idleWeight {
            begin(.idlePicking, index: index, pose: &pose)
        } else {
            begin(.walking, index: index, pose: &pose)
        }
    }

    private mutating func begin(_ phase: CrawlPhase, index: Int, pose: inout ShrimpPose) {
        pose.phase = phase
        minds[index].phaseAge = 0
        switch phase {
        case .idlePicking:
            minds[index].phaseLimit = minds[index].rng.range(
                motion.idleDuration.lowerBound,
                motion.idleDuration.upperBound
            )
        case .walking:
            minds[index].phaseLimit = minds[index].rng.range(
                motion.walkDuration.lowerBound,
                motion.walkDuration.upperBound
            )
        case .settling:
            minds[index].phaseLimit = minds[index].rng.range(
                motion.settleDuration.lowerBound,
                motion.settleDuration.upperBound
            )
        case .drifting:
            minds[index].phaseLimit = minds[index].rng.range(
                motion.driftDuration.lowerBound,
                motion.driftDuration.upperBound
            )
        default:
            minds[index].phaseLimit = motion.maxDuration(for: phase)
        }
        pose.headingRadians = minds[index].heading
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
        let landing = Self.floorPose(
            feet: target,
            heading: minds[index].heading,
            surface: surface,
            phase: .drifting,
            body: body,
            antennaAngle: pose.antennaAngle,
            legPhase: pose.legPhase,
            tailCurl: 0
        )
        guard body.clearsSurface(surface, feet: landing.feet, orientation: landing.orientation) else {
            return false
        }
        for step in 1...6 {
            let t = Double(step) / 6
            let sampleFeet = SurfaceVec3(
                x: pose.x + sin(back) * distance * Self.smooth(t),
                y: pose.y + sin(t * .pi) * lengthIn * motion.flickLiftBodyLengths,
                z: pose.z + cos(back) * distance * Self.smooth(t)
            )
            let curled = ShrimpBody.make(look: look, lengthIn: lengthIn, antennaAngle: pose.antennaAngle, tailCurl: t)
            if !curled.clearsSurface(surface, feet: sampleFeet, orientation: pose.orientation) {
                return false
            }
        }
        minds[index].phaseAge = 0
        minds[index].phaseLimit = motion.flickDuration
        minds[index].flickDistance = distance
        minds[index].flickHeading = minds[index].heading
        minds[index].flickOrigin = pose.feet
        minds[index].flickLandQ = landing.orientation
        return true
    }

    private mutating func walk(_ pose: ShrimpPose, index: Int, dt: Double, surface: AquariumSurface) -> ShrimpPose {
        var desired = minds[index].heading + minds[index].rng.signed(0.15) * dt
        let body = body(mind: minds[index], tailCurl: 0)
        let clearance = Self.clearance(heading: minds[index].heading, surface: surface, body: body, feet: pose.feet)
        if clearance.distance < clearance.extent + motion.wallTurnMargin {
            desired = Self.away(clearance.wall)
        }
        minds[index].heading = Self.turn(minds[index].heading, toward: desired, maxStep: 8 * .pi / 180)
        let speed = motion.walkSpeedBodyLengths * lengthIn
        let next = SurfaceVec3(
            x: pose.x + sin(minds[index].heading) * speed * dt,
            y: pose.y,
            z: pose.z + cos(minds[index].heading) * speed * dt
        )
        let candidate = Self.floorPose(
            feet: next,
            heading: minds[index].heading,
            surface: surface,
            phase: .walking,
            body: body,
            antennaAngle: pose.antennaAngle,
            legPhase: pose.legPhase,
            tailCurl: 0
        )
        if body.clearsSurface(surface, feet: candidate.feet, orientation: candidate.orientation) {
            return candidate
        }
        let turned = Self.turn(minds[index].heading, toward: minds[index].heading + .pi / 2, maxStep: 8 * .pi / 180)
        let turnedPose = Self.floorPose(
            feet: pose.feet,
            heading: turned,
            surface: surface,
            phase: .walking,
            body: body,
            antennaAngle: pose.antennaAngle,
            legPhase: pose.legPhase,
            tailCurl: 0
        )
        guard body.clearsSurface(surface, feet: turnedPose.feet, orientation: turnedPose.orientation) else {
            return pose
        }
        minds[index].heading = turned
        return turnedPose
    }

    private func grounded(_ pose: ShrimpPose, index: Int, surface: AquariumSurface, phase: CrawlPhase) -> ShrimpPose {
        Self.floorPose(
            feet: pose.feet,
            heading: minds[index].heading,
            surface: surface,
            phase: phase,
            body: body(mind: minds[index], tailCurl: 0),
            antennaAngle: pose.antennaAngle,
            legPhase: pose.legPhase,
            tailCurl: 0
        )
    }

    private mutating func flick(_ pose: ShrimpPose, index: Int) -> ShrimpPose {
        let t = min(1, minds[index].phaseAge / motion.flickDuration)
        let back = minds[index].flickHeading + .pi
        let traveled = minds[index].flickDistance * Self.smooth(t)
        let lift = sin(t * .pi) * lengthIn * motion.flickLiftBodyLengths
        var next = pose
        next.x = minds[index].flickOrigin.x + sin(back) * traveled
        next.z = minds[index].flickOrigin.z + cos(back) * traveled
        next.y = minds[index].flickOrigin.y + lift
        next.phase = .flicking
        next.tailCurl = t
        next.headingRadians = minds[index].flickHeading
        next = Self.blendOrientation(from: pose, toward: Self.pose(next, orientation: minds[index].flickLandQ), maxDegrees: 8)
        let surface = surfaceModel()
        if !body(for: next).clearsSurface(surface, feet: next.feet, orientation: next.orientation) {
            next.tailCurl = pose.tailCurl
        }
        if t >= 1 {
            let landed = Self.floorPose(
                feet: next.feet,
                heading: minds[index].flickHeading,
                surface: surface,
                phase: .drifting,
                body: body(mind: minds[index], tailCurl: 0),
                antennaAngle: next.antennaAngle,
                legPhase: next.legPhase,
                tailCurl: 0
            )
            let blended = Self.blendOrientation(from: pose, toward: landed, maxDegrees: 8)
            next = body(for: blended).clearsSurface(surface, feet: blended.feet, orientation: blended.orientation) ? blended : landed
            next.phase = .drifting
            minds[index].phaseAge = 0
            minds[index].phaseLimit = minds[index].rng.range(
                motion.driftDuration.lowerBound,
                motion.driftDuration.upperBound
            )
            minds[index].flickOrigin = next.feet
        }
        return next
    }

    private mutating func drift(_ pose: ShrimpPose, index: Int, surface: AquariumSurface) -> ShrimpPose {
        let t = min(1, minds[index].phaseAge / minds[index].phaseLimit)
        let floor = surface.floorSample(x: pose.x, z: pose.z)
        var next = pose
        next.y = max(floor.point.y, minds[index].flickOrigin.y + (floor.point.y - minds[index].flickOrigin.y) * Self.smooth(t))
        next.tailCurl = 0
        next.phase = .drifting
        let aligned = Self.floorPose(
            feet: next.feet,
            heading: minds[index].flickHeading,
            surface: surface,
            phase: .drifting,
            body: body(mind: minds[index], tailCurl: 0),
            antennaAngle: next.antennaAngle,
            legPhase: next.legPhase,
            tailCurl: 0
        )
        let blended = Self.blendOrientation(from: next, toward: aligned, maxDegrees: 8)
        if body(for: blended).clearsSurface(surface, feet: blended.feet, orientation: blended.orientation) {
            next = blended
            next.phase = .drifting
        }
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
            settled = Self.blendOrientation(from: pose, toward: settled, maxDegrees: 8)
            if body(for: settled).clearsSurface(surface, feet: settled.feet, orientation: settled.orientation) {
                begin(.settling, index: index, pose: &settled)
                return settled
            }
            next.y = floor.point.y
            next.tailCurl = 0
            return next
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
        let forward = Self.forward(heading: heading)
        var sample = surface.floorSample(x: feet.x, z: feet.z)
        var orientation = ShrimpQuat.frame(up: sample.normal, forward: forward)
        var placed = clampFloor(feet: sample.point, orientation: orientation, surface: surface, body: body)
        sample = surface.floorSample(x: placed.x, z: placed.z)
        placed = sample.point
        orientation = ShrimpQuat.frame(up: sample.normal, forward: forward)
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

    private static func pose(_ pose: ShrimpPose, orientation: ShrimpQuat) -> ShrimpPose {
        var next = pose
        let up = orientation.rotate(SurfaceVec3(x: 0, y: 1, z: 0))
        let forward = orientation.rotate(SurfaceVec3(x: 0, y: 0, z: 1))
        next.upX = up.x
        next.upY = up.y
        next.upZ = up.z
        next.forwardX = forward.x
        next.forwardY = forward.y
        next.forwardZ = forward.z
        next.qx = orientation.x
        next.qy = orientation.y
        next.qz = orientation.z
        next.qw = orientation.w
        return next
    }

    private static func blendOrientation(from previous: ShrimpPose, toward next: ShrimpPose, maxDegrees: Double) -> ShrimpPose {
        let limit = maxDegrees * .pi / 180
        let turn = previous.orientation.angle(to: next.orientation)
        guard turn > limit else { return next }
        let blended = ShrimpQuat.slerp(previous.orientation, next.orientation, t: limit / turn)
        var pose = next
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
        return pose
    }

    private static func clearance(
        heading: Double,
        surface: AquariumSurface,
        body: ShrimpBody,
        feet: SurfaceVec3
    ) -> (wall: GlassWall, distance: Double, extent: Double) {
        let nearest = surface.nearestWall(x: feet.x, z: feet.z)
        let sample = surface.floorSample(x: feet.x, z: feet.z)
        let orientation = ShrimpQuat.frame(up: sample.normal, forward: forward(heading: heading))
        let extent = extentTowardWall(wall: nearest.wall, orientation: orientation, body: body)
        return (nearest.wall, nearest.distance, extent)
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

    private static func extentTowardWall(wall: GlassWall, orientation: ShrimpQuat, body: ShrimpBody) -> Double {
        let points = body.worldPoints(feet: .zero, orientation: orientation)
        switch wall {
        case .right: return points.map(\.x).max() ?? 0
        case .left: return -(points.map(\.x).min() ?? 0)
        case .front: return points.map(\.z).max() ?? 0
        case .back: return -(points.map(\.z).min() ?? 0)
        }
    }

    private static func fits(feet: SurfaceVec3, heading: Double, surface: AquariumSurface, body: ShrimpBody) -> Bool {
        let sample = surface.floorSample(x: feet.x, z: feet.z)
        let orientation = ShrimpQuat.frame(up: sample.normal, forward: forward(heading: heading))
        return body.worldPoints(feet: sample.point, orientation: orientation).allSatisfy {
            surface.penetration($0) <= 1e-6
        }
    }

    private static func spreadStarts(
        count: Int,
        surface: AquariumSurface,
        lengthIn: Double,
        spacing: Double,
        body: ShrimpBody,
        rng: inout SplitMix64
    ) -> [SurfaceVec3] {
        let golden = Double.pi * (3 - sqrt(5))
        var points: [SurfaceVec3] = []
        let margin = lengthIn * 1.2
        for index in 0..<count {
            var chosen = surface.floorSample(x: 0, z: 0).point
            for attempt in 0..<120 {
                let radius = 0.5 * sqrt(Double(index) + 0.4) + Double(attempt) * 0.1
                let angle = Double(index) * golden + Double(attempt) * 0.31 + rng.signed(0.02)
                let x = min(max(radius * cos(angle), -surface.innerHalfLength + margin), surface.innerHalfLength - margin)
                let z = min(max(radius * sin(angle) * 0.5, -surface.innerHalfWidth + margin), surface.innerHalfWidth - margin)
                let candidate = surface.floorSample(x: x, z: z).point
                let spaced = points.allSatisfy({ hypot($0.x - candidate.x, $0.z - candidate.z) >= spacing })
                let orientation = ShrimpQuat.frame(
                    up: surface.floorSample(x: candidate.x, z: candidate.z).normal,
                    forward: SurfaceVec3(x: 0, y: 0, z: 1)
                )
                if spaced, body.clearsSurface(surface, feet: candidate, orientation: orientation) {
                    chosen = candidate
                    break
                }
                if attempt == 119, body.clearsSurface(surface, feet: candidate, orientation: orientation) {
                    chosen = candidate
                }
            }
            points.append(chosen)
        }
        return points
    }

    private static func away(_ wall: GlassWall) -> Double {
        switch wall {
        case .right: return -.pi / 2
        case .left: return .pi / 2
        case .front: return .pi
        case .back: return 0
        }
    }

    private static func forward(heading: Double) -> SurfaceVec3 {
        SurfaceVec3(x: sin(heading), y: 0, z: cos(heading))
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
