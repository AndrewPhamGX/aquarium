import Foundation

public struct DragAxisLock: Equatable, Sendable {
    public static let decisionDistancePoints = 10.0
    public static let yawOnlySlope = 0.5

    public enum Axis: Equatable, Sendable {
        case undecided
        case yawOnly
        case free
    }

    public private(set) var axis = Axis.undecided
    private var travel = 0.0
    private var netX = 0.0
    private var netY = 0.0
    private var pendingPitch = 0.0

    public init() {}

    public mutating func reset() {
        axis = .undecided
        travel = 0
        netX = 0
        netY = 0
        pendingPitch = 0
    }

    public mutating func pitchDelta(dx: Double, dy: Double) -> Double {
        travel += hypot(dx, dy)
        netX += dx
        netY += dy
        switch axis {
        case .yawOnly:
            return 0
        case .free:
            return dy
        case .undecided:
            pendingPitch += dy
            guard travel >= Self.decisionDistancePoints else { return 0 }
            if abs(netY) < Self.yawOnlySlope * abs(netX) {
                axis = .yawOnly
                pendingPitch = 0
                return 0
            }
            axis = .free
            let pitch = pendingPitch
            pendingPitch = 0
            return pitch
        }
    }
}
