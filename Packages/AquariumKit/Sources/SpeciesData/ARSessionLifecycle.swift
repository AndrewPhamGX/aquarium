public struct ARSessionLifecycle: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case idle
        case starting
        case running
    }

    public private(set) var phase: Phase
    public private(set) var generation: Int

    public init() {
        self.phase = .idle
        self.generation = 0
    }

    public var isActive: Bool {
        phase == .starting || phase == .running
    }

    @discardableResult
    public mutating func beginStart() -> Int? {
        guard phase == .idle else { return nil }
        generation += 1
        phase = .starting
        return generation
    }

    public mutating func finishStart() {
        if phase == .starting {
            phase = .running
        }
    }

    public mutating func failStart() {
        if phase == .starting {
            phase = .idle
        }
    }

    @discardableResult
    public mutating func beginStop() -> Int {
        generation += 1
        phase = .idle
        return generation
    }

    public func finishStop(_ stopGeneration: Int) -> Bool {
        stopGeneration == generation && phase == .idle
    }
}
