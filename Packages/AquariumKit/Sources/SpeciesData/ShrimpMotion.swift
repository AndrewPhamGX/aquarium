import Foundation

public struct ShrimpMotion: Equatable, Sendable {
    public var idleWeight: Double
    public var walkWeight: Double
    public var glassWeight: Double
    public var flickWeight: Double

    public var idleDuration: ClosedRange<Double>
    public var walkDuration: ClosedRange<Double>
    public var glassClimbDuration: Double
    public var glassGrazeDuration: ClosedRange<Double>
    public var glassDescendDuration: Double
    public var flickDuration: Double
    public var settleDuration: ClosedRange<Double>

    public var walkSpeedBodyLengths: Double
    public var headingJitter: Double
    public var flickBodyLengths: ClosedRange<Double>
    public var glassGrazeHeight: ClosedRange<Double>
    public var glassApproachDistance: Double
    public var maxStep: Double
    public var maxCatchUp: Double
    public var feetTolerance: Double
    public var minStartSpacing: Double
    public var antennaSplayRadians: Double

    public static let standard = ShrimpMotion(
        idleWeight: 0.46,
        walkWeight: 0.30,
        glassWeight: 0.11,
        flickWeight: 0.10,
        idleDuration: 2.0...3.6,
        walkDuration: 1.4...3.0,
        glassClimbDuration: 1.6,
        glassGrazeDuration: 1.4...2.2,
        glassDescendDuration: 1.6,
        flickDuration: 0.15,
        settleDuration: 1.0...2.0,
        walkSpeedBodyLengths: 0.30,
        headingJitter: 0.45,
        flickBodyLengths: 2.0...3.0,
        glassGrazeHeight: 1.4...2.4,
        glassApproachDistance: 0.55,
        maxStep: 1.0 / 15.0,
        maxCatchUp: 0.25,
        feetTolerance: 0.02,
        minStartSpacing: 0.85,
        antennaSplayRadians: .pi / 6
    )
}
