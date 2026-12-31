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
    var idleRun: Double
    var mossDwell: Double
    var escapeHeading: Double
    var escapeOrigin: SurfaceVec3
    var escaping: Bool
    var pitch: Double
    var stillFeet: SurfaceVec3
    var stillAge: Double
}

public struct ShrimpColony: Sendable {
    public private(set) var poses: [ShrimpPose]
    public private(set) var easedTurnSnaps = 0
    public var moss: MossClump?
    public var locomotion: Locomotion
    public var lengthIn: Double
    public var look: ShrimpLook
    public var motion: ShrimpMotion
    public let seed: UInt64

    private var minds: [ShrimpMind]
    private var accumulator: Double
    private let tank: Tank
    private let envelopeRadius: Double
    private var mossEase: [Double]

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
        self.mossEase = []
        let envelopeBody = ShrimpBody.make(look: self.look, lengthIn: lengthIn, antennaAngle: 0.18, tailCurl: 0)
        self.envelopeRadius = Self.tiltedRadius(envelopeBody)

        var colonyRNG = SplitMix64(seed: seed)
        let surface = AquariumSurface(tank: tank, moss: moss)
        let startBody = ShrimpBody.make(look: self.look, lengthIn: lengthIn, antennaAngle: 0, tailCurl: 0)
        let starts = Self.spreadStarts(
            count: count,
            surface: surface,
            lengthIn: lengthIn,
            spacing: max(motion.minStartSpacing, lengthIn * 0.35),
            body: startBody,
            envelopeRadius: envelopeRadius,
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
                flickLandQ: .identity,
                idleRun: 0,
                mossDwell: 0,
                escapeHeading: heading,
                escapeOrigin: starts[index],
                escaping: false,
                pitch: 0,
                stillFeet: starts[index],
                stillAge: 0
            )
            let phase: CrawlPhase = locomotion == .crawl ? .idlePicking : .paused
            var pose = floorPose(
                feet: starts[index],
                heading: heading,
                surface: surface,
                phase: phase,
                body: body(mind: mind, tailCurl: 0),
                antennaAngle: 0,
                tailCurl: 0
            )
            if !body(mind: mind, tailCurl: 0).clearsSurface(surface, feet: pose.feet, orientation: pose.orientation) {
                pose = clearingStart(
                    heading: heading,
                    surface: surface,
                    phase: phase,
                    body: body(mind: mind, tailCurl: 0),
                    existing: poses.map(\.feet)
                )
            }
            if poses.contains(where: { hypot($0.x - pose.x, $0.z - pose.z) < motion.minStartSpacing }) {
                pose = clearingStart(
                    heading: heading,
                    surface: surface,
                    phase: phase,
                    body: body(mind: mind, tailCurl: 0),
                    existing: poses.map(\.feet)
                )
            }
            poses.append(pose)
            minds.append(mind)
            mossEase.append(0)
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
        // 30 substeps cover 0.5 s. Below 2 fps the leftover frame time is dropped on purpose.
        if steps == motion.maxSubsteps, accumulator >= motion.fixedDt {
            accumulator = motion.fixedDt
        }
    }

    public mutating func setMoss(_ moss: MossClump?) {
        self.moss = moss
        let surface = surfaceModel()
        for index in poses.indices {
            if poses[index].phase == .flicking || poses[index].phase == .drifting {
                continue
            }
            let target = floorPose(
                feet: poses[index].feet,
                heading: minds[index].heading,
                surface: surface,
                phase: poses[index].phase,
                body: body(mind: minds[index], tailCurl: poses[index].tailCurl),
                antennaAngle: poses[index].antennaAngle,
                tailCurl: poses[index].tailCurl
            )
            mossEase[index] = target.y - poses[index].y
            poses[index].x = target.x
            poses[index].z = target.z
            poses[index].surface = target.surface
        }
    }

    mutating func placeForTesting(index: Int, x: Double, z: Double) {
        let surface = surfaceModel()
        poses[index] = floorPose(
            feet: surface.floorSample(x: x, z: z).point,
            heading: minds[index].heading,
            surface: surface,
            phase: poses[index].phase,
            body: body(mind: minds[index], tailCurl: 0),
            antennaAngle: poses[index].antennaAngle,
            tailCurl: 0
        )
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
        if mossEase[index] != 0 {
            let step = min(abs(mossEase[index]), 0.04 * dt * 60)
            let direction = mossEase[index] > 0 ? 1.0 : -1.0
            poses[index].y += direction * step
            mossEase[index] -= direction * step
            if abs(mossEase[index]) < 1e-6 { mossEase[index] = 0 }
        }
        minds[index].phaseAge += dt
        minds[index].flickCooldown -= dt
        let sway = poses[index].phase == .walking ? 12.0 : 4.0
        minds[index].antennaPhase += dt * sway
        var pose = poses[index]
        let previousAntenna = pose.antennaAngle
        pose.antennaAngle = sin(minds[index].antennaPhase) * 0.18

        guard locomotion == .crawl else {
            pose.phase = .paused
            poses[index] = pose
            return
        }

        let surface = surfaceModel()
        switch pose.phase {
        case .idlePicking, .settling, .paused:
            minds[index].idleRun += dt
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
            let previous = pose
            pose = walk(pose, index: index, dt: dt, surface: surface)
            pose = Self.blendOrientation(from: previous, toward: pose, maxDegrees: 8)
            minds[index].idleRun = 0
            if minds[index].phaseAge >= minds[index].phaseLimit {
                begin(.idlePicking, index: index, pose: &pose)
            }
        case .flicking:
            pose = flick(pose, index: index)
        case .drifting:
            pose = drift(pose, index: index, surface: surface)
        }
        var drawn = body(for: pose)
        if !drawn.clearsSurface(surface, feet: pose.feet, orientation: pose.orientation) {
            pose.antennaAngle = previousAntenna
            drawn = body(for: pose)
        }
        if !drawn.clearsSurface(surface, feet: pose.feet, orientation: pose.orientation) {
            let deficit = drawn.floorDeficit(surface: surface, feet: pose.feet, orientation: pose.orientation)
            if deficit > 0 {
                let floor = surface.floorHeight(x: pose.x, z: pose.z)
                pose.y += pose.surface == .moss ? deficit : min(deficit, max(0, 0.009 - (pose.y - floor)))
            }
            drawn = body(for: pose)
        }
        if !drawn.clearsSurface(surface, feet: pose.feet, orientation: pose.orientation) {
            let nextPhase = pose.phase
            pose = poses[index]
            pose.phase = nextPhase
            let held = body(for: pose)
            let deficit = held.floorDeficit(surface: surface, feet: pose.feet, orientation: pose.orientation)
            if deficit > 0 {
                let floor = surface.floorHeight(x: pose.x, z: pose.z)
                pose.y += pose.surface == .moss ? deficit : min(deficit, max(0, 0.009 - (pose.y - floor)))
            }
        }
        let turn = poses[index].orientation.angle(to: pose.orientation)
        if turn > 8 * .pi / 180 {
            let blended = Self.blendOrientation(from: poses[index], toward: pose, maxDegrees: 8)
            if body(for: blended).clearsSurface(surface, feet: blended.feet, orientation: blended.orientation) {
                pose = blended
            }
        }
        if !body(for: pose).clearsSurface(surface, feet: pose.feet, orientation: pose.orientation) {
            let phase = pose.phase
            pose = poses[index]
            pose.phase = phase
            if let moss {
                minds[index].heading = atan2(pose.x - moss.x, pose.z - moss.z)
                pose.headingRadians = minds[index].heading
            }
        }
        if pose.feet.distance(to: minds[index].stillFeet) >= 0.05 {
            minds[index].stillFeet = pose.feet
            minds[index].stillAge = 0
        } else {
            minds[index].stillAge += dt
        }
        let nearMoss = moss.map { $0.radialDistance(x: pose.x, z: pose.z) <= $0.radius + lengthIn } ?? false
        let nearWall = surface.nearestWall(x: pose.x, z: pose.z).distance <= lengthIn
        let creepAfter = (nearMoss || nearWall) ? 20.0 : 45.0
        if minds[index].stillAge >= creepAfter, pose.phase == .idlePicking || pose.phase == .settling {
            let step = min(0.02, max(motion.walkSpeedBodyLengths * lengthIn * dt, 0.01))
            for heading in [minds[index].heading + .pi, minds[index].heading + .pi / 2, minds[index].heading - .pi / 2, minds[index].heading] {
                let feet = SurfaceVec3(
                    x: pose.x + sin(heading) * step,
                    y: pose.y,
                    z: pose.z + cos(heading) * step
                )
                var crept = floorPose(
                    feet: feet,
                    heading: minds[index].heading,
                    surface: surface,
                    phase: pose.phase,
                    body: body(mind: minds[index], tailCurl: 0),
                    antennaAngle: pose.antennaAngle,
                    tailCurl: 0
                )
                crept = Self.pose(crept, orientation: pose.orientation)
                if body(for: crept).clearsSurface(surface, feet: crept.feet, orientation: crept.orientation) {
                    pose = crept
                    break
                }
            }
        }
        if lengthIn >= 2,
           nearMoss || nearWall,
           (minds[index].stillAge >= 10 || minds[index].escaping),
           pose.phase == .walking || pose.phase == .idlePicking || pose.phase == .settling {
            if !minds[index].escaping {
                minds[index].escaping = true
                minds[index].escapeOrigin = pose.feet
                minds[index].escapeHeading = minds[index].heading + .pi
            }
            let headings = [
                minds[index].escapeHeading,
                minds[index].escapeHeading + .pi / 2,
                minds[index].escapeHeading - .pi / 2,
                minds[index].escapeHeading + .pi,
            ]
            var stepped = false
            for rate in [1.2, 0.6, 0.3] {
                let step = rate * dt
                for heading in headings {
                    let feet = SurfaceVec3(
                        x: pose.x + sin(heading) * step,
                        y: pose.y,
                        z: pose.z + cos(heading) * step
                    )
                    var held = floorPose(
                        feet: feet,
                        heading: heading,
                        surface: surface,
                        phase: pose.phase,
                        body: body(mind: minds[index], tailCurl: 0),
                        antennaAngle: pose.antennaAngle,
                        tailCurl: 0
                    )
                    held = Self.pose(held, orientation: pose.orientation)
                    if held.feet.distance(to: pose.feet) <= 0.1,
                       body(for: held).clearsSurface(surface, feet: held.feet, orientation: held.orientation) {
                        pose = held
                        minds[index].heading = heading
                        minds[index].escapeHeading = heading
                        pose.headingRadians = heading
                        stepped = true
                        break
                    }
                }
                if stepped { break }
            }
            if pose.feet.distance(to: minds[index].escapeOrigin) >= 0.08 {
                minds[index].stillFeet = pose.feet
                minds[index].stillAge = 0
                minds[index].escaping = false
                if let moss, nearMoss {
                    minds[index].heading = atan2(pose.x - moss.x, pose.z - moss.z)
                } else if nearWall {
                    minds[index].heading = Self.away(surface.nearestWall(x: pose.x, z: pose.z).wall)
                }
                pose.headingRadians = minds[index].heading
            }
        }
        if pose.phase != .flicking && pose.phase != .drifting,
           poses[index].orientation.angle(to: pose.orientation) > (180 * dt / 0.3) * .pi / 180 {
            let blended = Self.blendOrientation(
                from: poses[index],
                toward: pose,
                maxDegrees: 180 * dt / 0.3
            )
            if body(for: blended).clearsSurface(surface, feet: blended.feet, orientation: blended.orientation) {
                pose = blended
            } else {
                easedTurnSnaps += 1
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
        if minds[index].idleRun < 60, roll < motion.idleWeight {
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
        let landing = floorPose(
            feet: target,
            heading: minds[index].heading,
            surface: surface,
            phase: .drifting,
            body: body,
            antennaAngle: pose.antennaAngle,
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
        if let moss = surface.moss, !minds[index].escaping, minds[index].rng.unit() < 0.032 {
            desired = atan2(moss.x - pose.x, moss.z - pose.z)
        }
        let body = body(mind: minds[index], tailCurl: 0)
        let clearance = surface.nearestWall(x: pose.x, z: pose.z)
        if clearance.distance < envelopeRadius + motion.wallTurnMargin {
            desired = Self.away(clearance.wall)
        }
        minds[index].heading = Self.turn(minds[index].heading, toward: desired, maxStep: 8 * .pi / 180)
        let speed = motion.walkSpeedBodyLengths * lengthIn
        let next = SurfaceVec3(
            x: pose.x + sin(minds[index].heading) * speed * dt,
            y: pose.y,
            z: pose.z + cos(minds[index].heading) * speed * dt
        )
        let candidate = floorPose(
            feet: next,
            heading: minds[index].heading,
            surface: surface,
            phase: .walking,
            body: body,
            antennaAngle: pose.antennaAngle,
            tailCurl: 0
        )
        if body.clearsSurface(surface, feet: candidate.feet, orientation: candidate.orientation) {
            minds[index].escaping = false
            noteMoss(index: index, pose: candidate, dt: dt)
            return candidate
        }
        if let moss = surface.moss, walkingOntoMoss(pose: pose, moss: moss) {
            let step = speed * dt
            let distance = hypot(pose.x - moss.x, pose.z - moss.z)
            let onto = SurfaceVec3(
                x: pose.x + (moss.x - pose.x) / max(distance, 1e-6) * step,
                y: pose.y,
                z: pose.z + (moss.z - pose.z) / max(distance, 1e-6) * step
            )
            let climbed = floorPose(
                feet: onto,
                heading: minds[index].heading,
                surface: surface,
                phase: .walking,
                body: body,
                antennaAngle: pose.antennaAngle,
                tailCurl: 0
            )
            if climbed.feet.distance(to: pose.feet) <= 0.1,
               body.clearsSurface(surface, feet: climbed.feet, orientation: climbed.orientation) {
                noteMoss(index: index, pose: climbed, dt: dt)
                return climbed
            }
        }
        if minds[index].escaping, pose.feet.distance(to: minds[index].escapeOrigin) < 0.05 {
            minds[index].heading = Self.turn(
                minds[index].heading,
                toward: minds[index].escapeHeading,
                maxStep: 8 * .pi / 180
            )
        }
        let headings = [
            minds[index].heading + .pi,
            minds[index].heading + .pi / 2,
            minds[index].heading - .pi / 2,
        ]
        for heading in headings {
            let turned = Self.turn(minds[index].heading, toward: heading, maxStep: 8 * .pi / 180)
            let feet = SurfaceVec3(
                x: pose.x + sin(turned) * speed * dt,
                y: pose.y,
                z: pose.z + cos(turned) * speed * dt
            )
            let escaped = floorPose(
                feet: feet,
                heading: turned,
                surface: surface,
                phase: .walking,
                body: body,
                antennaAngle: pose.antennaAngle,
                tailCurl: 0
            )
            if body.clearsSurface(surface, feet: escaped.feet, orientation: escaped.orientation) {
                minds[index].heading = turned
                minds[index].escaping = true
                minds[index].escapeHeading = heading
                minds[index].escapeOrigin = pose.feet
                noteMoss(index: index, pose: escaped, dt: dt)
                return escaped
            }
        }
        return pose
    }

    private func walkingOntoMoss(pose: ShrimpPose, moss: MossClump) -> Bool {
        let distance = hypot(pose.x - moss.x, pose.z - moss.z)
        guard distance > moss.radius * 0.85, distance < moss.radius + lengthIn else { return false }
        let toward = atan2(moss.x - pose.x, moss.z - pose.z)
        var delta = toward - pose.headingRadians
        while delta > .pi { delta -= .pi * 2 }
        while delta < -.pi { delta += .pi * 2 }
        return abs(delta) < .pi / 2
    }

    private mutating func noteMoss(index: Int, pose: ShrimpPose, dt: Double) {
        if pose.surface == .moss {
            minds[index].mossDwell += dt
            if minds[index].mossDwell >= 24, let moss {
                minds[index].heading = atan2(pose.x - moss.x, pose.z - moss.z)
                minds[index].mossDwell = 0
            }
        } else {
            minds[index].mossDwell = 0
        }
    }

    private func grounded(_ pose: ShrimpPose, index: Int, surface: AquariumSurface, phase: CrawlPhase) -> ShrimpPose {
        floorPose(
            feet: pose.feet,
            heading: minds[index].heading,
            surface: surface,
            phase: phase,
            body: body(mind: minds[index], tailCurl: 0),
            antennaAngle: pose.antennaAngle,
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
            let landed = floorPose(
                feet: next.feet,
                heading: minds[index].flickHeading,
                surface: surface,
                phase: .drifting,
                body: body(mind: minds[index], tailCurl: 0),
                antennaAngle: next.antennaAngle,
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
        let aligned = floorPose(
            feet: next.feet,
            heading: minds[index].flickHeading,
            surface: surface,
            phase: .drifting,
            body: body(mind: minds[index], tailCurl: 0),
            antennaAngle: next.antennaAngle,
            tailCurl: 0
        )
        let blended = Self.blendOrientation(from: next, toward: aligned, maxDegrees: 8)
        if body(for: blended).clearsSurface(surface, feet: blended.feet, orientation: blended.orientation) {
            next = blended
            next.phase = .drifting
        }
        if t >= 1 || minds[index].phaseAge > motion.driftDuration.upperBound + 0.5 {
            var settled = floorPose(
                feet: floor.point,
                heading: minds[index].flickHeading,
                surface: surface,
                phase: .settling,
                body: body(mind: minds[index], tailCurl: 0),
                antennaAngle: pose.antennaAngle,
                tailCurl: 0
            )
            settled = Self.blendOrientation(from: pose, toward: settled, maxDegrees: 8)
            if body(for: settled).clearsSurface(surface, feet: settled.feet, orientation: settled.orientation)
                || minds[index].phaseAge > motion.driftDuration.upperBound + 0.5 {
                begin(.settling, index: index, pose: &settled)
                return settled
            }
            next.y = floor.point.y
            next.tailCurl = 0
            return next
        }
        return next
    }

    private func floorPose(
        feet: SurfaceVec3,
        heading: Double,
        surface: AquariumSurface,
        phase: CrawlPhase,
        body: ShrimpBody,
        antennaAngle: Double,
        tailCurl: Double
    ) -> ShrimpPose {
        let forward = Self.forward(heading: heading)
        var sample = surface.floorSample(x: feet.x, z: feet.z)
        var orientation = ShrimpQuat.frame(up: sample.normal, forward: forward)
        var placed = Self.clampFloor(feet: sample.point, surface: surface, radius: envelopeRadius)
        sample = surface.floorSample(x: placed.x, z: placed.z)
        placed = sample.point
        orientation = ShrimpQuat.frame(up: sample.normal, forward: forward)
        placed = Self.clampFloor(feet: placed, surface: surface, radius: envelopeRadius)
        sample = surface.floorSample(x: placed.x, z: placed.z)
        placed.y = sample.point.y
        orientation = ShrimpQuat.frame(up: sample.normal, forward: forward)
        orientation = pitchedOrientation(
            feet: placed,
            base: orientation,
            forward: forward,
            surface: surface,
            body: body
        )
        for _ in 0..<3 {
            let deficit = body.floorDeficit(surface: surface, feet: placed, orientation: orientation)
            if deficit > 0 {
                if sample.surface == .moss {
                    placed.y += deficit
                } else {
                    placed.y += min(deficit, max(0, 0.009 - (placed.y - sample.point.y)))
                }
            }
            var pushX = 0.0
            var pushZ = 0.0
            for point in body.clearancePoints(feet: placed, orientation: orientation) {
                if point.x > surface.innerHalfLength { pushX = min(pushX, surface.innerHalfLength - point.x) }
                if point.x < -surface.innerHalfLength { pushX = max(pushX, -surface.innerHalfLength - point.x) }
                if point.z > surface.innerHalfWidth { pushZ = min(pushZ, surface.innerHalfWidth - point.z) }
                if point.z < -surface.innerHalfWidth { pushZ = max(pushZ, -surface.innerHalfWidth - point.z) }
            }
            if abs(pushX) < 1e-9, abs(pushZ) < 1e-9 { break }
            placed.x += pushX
            placed.z += pushZ
            sample = surface.floorSample(x: placed.x, z: placed.z)
            placed.y = sample.point.y
            orientation = ShrimpQuat.frame(up: sample.normal, forward: forward)
        }
        let up = orientation.rotate(SurfaceVec3(x: 0, y: 1, z: 0))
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

    private static func tiltedRadius(_ body: ShrimpBody) -> Double {
        var radius = body.horizontalRadius()
        for headingStep in 0..<12 {
            let heading = Double(headingStep) / 12 * .pi * 2
            for tiltStep in 0...6 {
                let tilt = Double(tiltStep) / 6 * 0.7
                let up = SurfaceVec3(x: sin(tilt) * cos(heading), y: cos(tilt), z: sin(tilt) * sin(heading))
                let forward = SurfaceVec3(x: sin(heading), y: 0, z: cos(heading))
                let orientation = ShrimpQuat.frame(up: up, forward: forward)
                for part in body.parts {
                    for step in 0..<24 {
                        let angle = Double(step) / 24 * .pi * 2
                        let direction = SurfaceVec3(x: cos(angle), y: 0, z: sin(angle))
                        let point = body.supportPoint(
                            part: part,
                            feet: .zero,
                            orientation: orientation,
                            direction: direction
                        )
                        radius = max(radius, hypot(point.x, point.z))
                    }
                }
            }
        }
        return radius + 0.01
    }

    private func pitchedOrientation(
        feet: SurfaceVec3,
        base: ShrimpQuat,
        forward: SurfaceVec3,
        surface: AquariumSurface,
        body: ShrimpBody
    ) -> ShrimpQuat {
        var best = base
        var bestDeficit = body.floorDeficit(surface: surface, feet: feet, orientation: base)
        guard bestDeficit > 0 else { return base }
        let up = base.rotate(SurfaceVec3(x: 0, y: 1, z: 0))
        var axis = up.cross(forward)
        if axis.length < 1e-8 { axis = SurfaceVec3(x: 1, y: 0, z: 0) }
        axis = axis.normalized()
        for step in 1...24 {
            let pitch = Double(step) * 2 * .pi / 180
            for sign in [-1.0, 1.0] {
                let tilted = ShrimpQuat.axisAngle(axis: axis, angle: sign * pitch) * base
                let deficit = body.floorDeficit(surface: surface, feet: feet, orientation: tilted)
                if deficit <= 1e-6 {
                    return tilted
                }
                if deficit < bestDeficit {
                    bestDeficit = deficit
                    best = tilted
                }
            }
        }
        return best
    }

    private static func clampFloor(
        feet: SurfaceVec3,
        surface: AquariumSurface,
        radius: Double
    ) -> SurfaceVec3 {
        var next = feet
        next.x = min(max(next.x, -surface.innerHalfLength + radius), surface.innerHalfLength - radius)
        next.z = min(max(next.z, -surface.innerHalfWidth + radius), surface.innerHalfWidth - radius)
        return next
    }

    private static func spreadStarts(
        count: Int,
        surface: AquariumSurface,
        lengthIn: Double,
        spacing: Double,
        body: ShrimpBody,
        envelopeRadius: Double,
        rng: inout SplitMix64
    ) -> [SurfaceVec3] {
        let golden = Double.pi * (3 - sqrt(5))
        var points: [SurfaceVec3] = []
        let margin = lengthIn * 1.2
        for index in 0..<count {
            var chosen = surface.floorSample(x: 0, z: 0).point
            for attempt in 0..<240 {
                let radius = 0.5 * sqrt(Double(index) + 0.4) + Double(attempt) * 0.1
                let angle = Double(index) * golden + Double(attempt) * 0.31 + rng.signed(0.02)
                let x = min(max(radius * cos(angle), -surface.innerHalfLength + margin), surface.innerHalfLength - margin)
                let z = min(max(radius * sin(angle) * 0.5, -surface.innerHalfWidth + margin), surface.innerHalfWidth - margin)
                var candidate = surface.floorSample(x: x, z: z).point
                candidate = Self.clampFloor(feet: candidate, surface: surface, radius: envelopeRadius)
                let spaced = points.allSatisfy({ hypot($0.x - candidate.x, $0.z - candidate.z) >= spacing })
                let sample = surface.floorSample(x: candidate.x, z: candidate.z)
                let orientation = ShrimpQuat.frame(
                    up: sample.normal,
                    forward: SurfaceVec3(x: 0, y: 0, z: 1)
                )
                let feet = sample.point
                let deficit = body.floorDeficit(surface: surface, feet: feet, orientation: orientation)
                if deficit > 1e-6 { continue }
                if spaced, surface.floorSurface(x: feet.x, z: feet.z) != .moss,
                   body.clearsSurface(surface, feet: feet, orientation: orientation) {
                    chosen = candidate
                    break
                }
            }
            if points.contains(where: { hypot($0.x - chosen.x, $0.z - chosen.z) < spacing }) {
                chosen = Self.fallbackStart(surface: surface, spacing: spacing, existing: points, margin: margin)
            }
            points.append(chosen)
        }
        return points
    }

    private func clearingStart(
        heading: Double,
        surface: AquariumSurface,
        phase: CrawlPhase,
        body: ShrimpBody,
        existing: [SurfaceVec3]
    ) -> ShrimpPose {
        let margin = 0.4
        let step = 0.25
        var best: ShrimpPose?
        var bestGap = -1.0
        var x = -surface.innerHalfLength + margin
        while x <= surface.innerHalfLength - margin {
            var z = -surface.innerHalfWidth + margin
            while z <= surface.innerHalfWidth - margin {
                let candidate = floorPose(
                    feet: surface.floorSample(x: x, z: z).point,
                    heading: heading,
                    surface: surface,
                    phase: phase,
                    body: body,
                    antennaAngle: 0,
                    tailCurl: 0
                )
                let gap = existing.map { hypot($0.x - candidate.x, $0.z - candidate.z) }.min() ?? .infinity
                if candidate.surface != .moss,
                   body.clearsSurface(surface, feet: candidate.feet, orientation: candidate.orientation),
                   gap > bestGap {
                    bestGap = gap
                    best = candidate
                }
                z += step
            }
            x += step
        }
        return best ?? floorPose(
            feet: surface.floorSample(x: 0, z: 0).point,
            heading: heading,
            surface: surface,
            phase: phase,
            body: body,
            antennaAngle: 0,
            tailCurl: 0
        )
    }

    private static func fallbackStart(
        surface: AquariumSurface,
        spacing: Double,
        existing: [SurfaceVec3],
        margin: Double
    ) -> SurfaceVec3 {
        var best = surface.floorSample(x: 0, z: 0).point
        var bestGap = -1.0
        let step = max(spacing, 0.4)
        var x = -surface.innerHalfLength + margin
        while x <= surface.innerHalfLength - margin {
            var z = -surface.innerHalfWidth + margin
            while z <= surface.innerHalfWidth - margin {
                let candidate = surface.floorSample(x: x, z: z).point
                if surface.floorSurface(x: candidate.x, z: candidate.z) == .moss { 
                    z += step
                    continue
                }
                let gap = existing.map { hypot($0.x - candidate.x, $0.z - candidate.z) }.min() ?? .infinity
                if gap > bestGap {
                    bestGap = gap
                    best = candidate
                }
                z += step
            }
            x += step
        }
        return best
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
