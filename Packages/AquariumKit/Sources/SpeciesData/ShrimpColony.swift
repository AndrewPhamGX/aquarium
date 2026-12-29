import Foundation

public enum CrawlPhase: String, Equatable, Sendable {
    case crawling
    case paused
    case paddling
    case flicking
}

public enum CrawlSurface: Equatable, Sendable {
    case substrate
    case moss
    case glassFront
    case glassBack
    case glassLeft
    case glassRight
}

public struct MossClump: Equatable, Sendable {
    public var x: Double
    public var z: Double
    public var radius: Double
    public var height: Double

    public init(x: Double, z: Double, radius: Double, height: Double) {
        self.x = x
        self.z = z
        self.radius = radius
        self.height = height
    }

    public static let starter = MossClump(x: 4, z: 0, radius: 2.2, height: 1.1)
}

public struct ShrimpPose: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double
    public var headingRadians: Double
    public var surface: CrawlSurface
    public var phase: CrawlPhase
    public var antennaTwitch: Double
    public var legPhase: Double
    public var tailCurl: Double

    public init(
        x: Double,
        y: Double,
        z: Double,
        headingRadians: Double,
        surface: CrawlSurface,
        phase: CrawlPhase,
        antennaTwitch: Double,
        legPhase: Double,
        tailCurl: Double
    ) {
        self.x = x
        self.y = y
        self.z = z
        self.headingRadians = headingRadians
        self.surface = surface
        self.phase = phase
        self.antennaTwitch = antennaTwitch
        self.legPhase = legPhase
        self.tailCurl = tailCurl
    }
}

public struct ShrimpColony: Sendable {
    public private(set) var poses: [ShrimpPose]
    public var moss: MossClump?
    public var locomotion: Locomotion
    public var lengthIn: Double

    private var elapsed: [Double]
    private var phaseAge: [Double]
    private var heading: [Double]
    private let tank: Tank

    public init(count: Int, tank: Tank, lengthIn: Double, locomotion: Locomotion, moss: MossClump?) {
        self.tank = tank
        self.lengthIn = lengthIn
        self.locomotion = locomotion
        self.moss = moss
        self.poses = []
        self.elapsed = Array(repeating: 0, count: count)
        self.phaseAge = Array(repeating: 0, count: count)
        self.heading = (0..<count).map { Double($0) * 0.7 }
        self.poses = (0..<count).map { index in
            Self.poseOnSubstrate(
                index: index,
                tank: tank,
                lengthIn: lengthIn,
                heading: heading[index],
                moss: moss
            )
        }
    }

    public mutating func step(deltaTime: Double) {
        for index in poses.indices {
            elapsed[index] += deltaTime
            phaseAge[index] += deltaTime
            poses[index] = advanced(index: index, deltaTime: deltaTime)
        }
    }

    public mutating func setMoss(_ moss: MossClump?) {
        self.moss = moss
        rehome()
    }

    public func allInsideTank() -> Bool {
        poses.allSatisfy { pose in
            Self.contains(pose: pose, tank: tank, lengthIn: lengthIn)
        }
    }

    public func noneFloating() -> Bool {
        poses.allSatisfy { pose in
            Self.isOnClaimedSurface(pose, tank: tank, moss: moss, lengthIn: lengthIn)
        }
    }

    private mutating func rehome() {
        for index in poses.indices {
            var pose = poses[index]
            if pose.surface == .moss {
                if let moss, Self.overlapsMoss(x: pose.x, z: pose.z, moss: moss) {
                    pose.y = Self.surfaceHeight(.moss, tank: tank, moss: moss, lengthIn: lengthIn)
                } else {
                    pose.surface = .substrate
                    pose.y = Self.surfaceHeight(.substrate, tank: tank, moss: moss, lengthIn: lengthIn)
                }
            }
            poses[index] = Self.clamped(pose, tank: tank, lengthIn: lengthIn, moss: moss)
        }
    }

    private mutating func advanced(index: Int, deltaTime: Double) -> ShrimpPose {
        var pose = poses[index]
        pose.antennaTwitch = sin(elapsed[index] * 9 + Double(index))
        pose.legPhase = elapsed[index] * 8
        guard locomotion == .crawl else {
            pose.phase = .paused
            pose.tailCurl = 0
            return Self.clamped(pose, tank: tank, lengthIn: lengthIn, moss: moss)
        }

        let cycle = elapsed[index] + Double(index) * 0.37
        if pose.phase == .flicking {
            pose.tailCurl = min(1, phaseAge[index] / 0.18)
            let back = 1.6 * deltaTime
            pose.x -= sin(heading[index]) * back
            pose.z -= cos(heading[index]) * back
            if phaseAge[index] >= 0.35 {
                pose.phase = .crawling
                pose.tailCurl = 0
                phaseAge[index] = 0
            }
        } else if pose.phase == .paddling {
            pose.tailCurl = 0
            let forward = 1.1 * deltaTime
            pose.x += sin(heading[index]) * forward
            pose.z += cos(heading[index]) * forward
            if phaseAge[index] >= 0.45 {
                pose.phase = .crawling
                phaseAge[index] = 0
            }
        } else if pose.phase == .paused {
            pose.tailCurl = 0
            if phaseAge[index] >= 0.8 {
                pose.phase = .crawling
                phaseAge[index] = 0
            }
        } else {
            pose.tailCurl = 0
            heading[index] += sin(cycle * 0.35) * deltaTime * 0.4
            let speed = 0.35
            pose.x += sin(heading[index]) * speed * deltaTime
            pose.z += cos(heading[index]) * speed * deltaTime
            if phaseAge[index] > 2.4, Int(cycle * 10) % 17 == 0 {
                pose.phase = .paused
                phaseAge[index] = 0
            } else if phaseAge[index] > 3.2, Int(cycle * 10) % 29 == 0 {
                pose.phase = .paddling
                phaseAge[index] = 0
            } else if elapsed[index] > 8, Int(elapsed[index] * 4) % 40 == 0 {
                pose.phase = .flicking
                phaseAge[index] = 0
            }
        }

        pose.headingRadians = heading[index]
        pose = Self.attachToSurface(pose, tank: tank, moss: moss, lengthIn: lengthIn)
        return Self.clamped(pose, tank: tank, lengthIn: lengthIn, moss: moss)
    }

    private static func poseOnSubstrate(
        index: Int,
        tank: Tank,
        lengthIn: Double,
        heading: Double,
        moss: MossClump?
    ) -> ShrimpPose {
        let x = Double((index % 5) - 2) * 1.4
        let z = Double((index / 5) % 3 - 1) * 1.3
        var pose = ShrimpPose(
            x: x,
            y: 0,
            z: z,
            headingRadians: heading,
            surface: .substrate,
            phase: .crawling,
            antennaTwitch: 0,
            legPhase: 0,
            tailCurl: 0
        )
        pose = attachToSurface(pose, tank: tank, moss: moss, lengthIn: lengthIn)
        return clamped(pose, tank: tank, lengthIn: lengthIn, moss: moss)
    }

    private static func attachToSurface(
        _ pose: ShrimpPose,
        tank: Tank,
        moss: MossClump?,
        lengthIn: Double
    ) -> ShrimpPose {
        var next = pose
        let glass = TankLayout.glassThicknessIn
        let margin = lengthIn * 0.35
        let innerX = tank.lengthIn / 2 - glass - margin
        let innerZ = tank.widthIn / 2 - glass - margin
        if abs(pose.x) > innerX - 0.15 {
            next.surface = pose.x >= 0 ? .glassRight : .glassLeft
        } else if abs(pose.z) > innerZ - 0.15 {
            next.surface = pose.z >= 0 ? .glassFront : .glassBack
        } else if let moss, overlapsMoss(x: pose.x, z: pose.z, moss: moss) {
            next.surface = .moss
        } else {
            next.surface = .substrate
        }
        next.y = surfaceHeight(next.surface, tank: tank, moss: moss, lengthIn: lengthIn)
        if next.surface == .glassLeft || next.surface == .glassRight {
            next.x = (next.surface == .glassRight ? 1 : -1) * (tank.lengthIn / 2 - glass - lengthIn * 0.12)
        }
        if next.surface == .glassFront || next.surface == .glassBack {
            next.z = (next.surface == .glassFront ? 1 : -1) * (tank.widthIn / 2 - glass - lengthIn * 0.12)
        }
        return next
    }

    private static func surfaceHeight(
        _ surface: CrawlSurface,
        tank: Tank,
        moss: MossClump?,
        lengthIn: Double
    ) -> Double {
        let glass = TankLayout.glassThicknessIn
        let substrateTop = glass + TankLayout.glassThicknessIn * 2
        let belly = lengthIn * 0.12
        switch surface {
        case .substrate:
            return substrateTop + belly
        case .moss:
            return substrateTop + (moss?.height ?? 0) + belly
        case .glassFront, .glassBack, .glassLeft, .glassRight:
            return max(substrateTop + belly, min(tank.heightIn * 0.45, substrateTop + 2.2))
        }
    }

    private static func overlapsMoss(x: Double, z: Double, moss: MossClump) -> Bool {
        let dx = x - moss.x
        let dz = z - moss.z
        return dx * dx + dz * dz <= moss.radius * moss.radius
    }

    private static func clamped(
        _ pose: ShrimpPose,
        tank: Tank,
        lengthIn: Double,
        moss: MossClump?
    ) -> ShrimpPose {
        var next = pose
        let glass = TankLayout.glassThicknessIn
        let margin = lengthIn * 0.45
        let minX = -tank.lengthIn / 2 + glass + margin
        let maxX = tank.lengthIn / 2 - glass - margin
        let minZ = -tank.widthIn / 2 + glass + margin
        let maxZ = tank.widthIn / 2 - glass - margin
        let minY = glass + lengthIn * 0.08
        let maxY = tank.heightIn - glass - lengthIn * 0.2
        next.x = min(max(next.x, minX), maxX)
        next.z = min(max(next.z, minZ), maxZ)
        next.y = min(max(next.y, minY), maxY)
        if next.surface == .moss {
            let stillOnMoss = moss.map { overlapsMoss(x: next.x, z: next.z, moss: $0) } ?? false
            if !stillOnMoss {
                next.surface = .substrate
                next.y = surfaceHeight(.substrate, tank: tank, moss: moss, lengthIn: lengthIn)
            }
        }
        return next
    }

    private static func contains(pose: ShrimpPose, tank: Tank, lengthIn: Double) -> Bool {
        let glass = TankLayout.glassThicknessIn
        let margin = lengthIn * 0.2
        return abs(pose.x) <= tank.lengthIn / 2 - glass - margin
            && abs(pose.z) <= tank.widthIn / 2 - glass - margin
            && pose.y >= glass
            && pose.y <= tank.heightIn - glass
    }

    private static func isOnClaimedSurface(
        _ pose: ShrimpPose,
        tank: Tank,
        moss: MossClump?,
        lengthIn: Double
    ) -> Bool {
        let expected = surfaceHeight(pose.surface, tank: tank, moss: moss, lengthIn: lengthIn)
        if pose.surface == .moss {
            guard let moss, overlapsMoss(x: pose.x, z: pose.z, moss: moss) else { return false }
        }
        return abs(pose.y - expected) < 0.05
    }
}
