import Foundation

public struct ShrimpMotion: Equatable, Sendable {
    public var idleWeight: Double
    public var walkWeight: Double

    public var idleDuration: ClosedRange<Double>
    public var walkDuration: ClosedRange<Double>
    public var flickInterval: ClosedRange<Double>
    public var flickDuration: Double
    public var driftDuration: ClosedRange<Double>
    public var settleDuration: ClosedRange<Double>

    public var walkSpeedBodyLengths: Double
    public var flickBodyLengths: ClosedRange<Double>
    public var flickLiftBodyLengths: Double
    public var fixedDt: Double
    public var maxSubsteps: Int
    public var feetTolerance: Double
    public var minStartSpacing: Double
    public var antennaSplayRadians: Double
    public var wallTurnMargin: Double

    public static let standard = ShrimpMotion(
        idleWeight: 0.55,
        walkWeight: 0.45,
        idleDuration: 1.8...3.0,
        walkDuration: 2.2...4.0,
        flickInterval: 30...60,
        flickDuration: 0.15,
        driftDuration: 1.0...2.0,
        settleDuration: 0.4...0.8,
        walkSpeedBodyLengths: 0.30,
        flickBodyLengths: 2.0...3.0,
        flickLiftBodyLengths: 0.35,
        fixedDt: 1.0 / 60.0,
        maxSubsteps: 8,
        feetTolerance: 0.01,
        minStartSpacing: 0.85,
        antennaSplayRadians: .pi / 6,
        wallTurnMargin: 0.12
    )

    public func maxDuration(for phase: CrawlPhase) -> Double {
        switch phase {
        case .idlePicking: return idleDuration.upperBound
        case .walking: return walkDuration.upperBound
        case .flicking: return flickDuration
        case .drifting: return driftDuration.upperBound
        case .settling: return settleDuration.upperBound
        case .paused: return .infinity
        }
    }
}
