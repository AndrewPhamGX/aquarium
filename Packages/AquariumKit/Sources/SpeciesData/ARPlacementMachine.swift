public enum ARPlacementState: Equatable, Sendable {
    case unsupported
    case cameraDenied
    case searchingForSurface
    case surfaceFound
    case placed
    case trackingInterrupted
}

public enum ARPlacementEvent: Equatable, Sendable {
    case start(arSupported: Bool)
    case cameraAuthorization(granted: Bool)
    case planeDetected
    case tapPlace
    case reposition
    case reset
    case trackingInterrupted
    case trackingRecovered
}

public struct ARPlacementMachine: Equatable, Sendable {
    public private(set) var state: ARPlacementState
    public private(set) var stateBeforeInterruption: ARPlacementState?

    public init(state: ARPlacementState = .searchingForSurface) {
        self.state = state
        self.stateBeforeInterruption = nil
    }

    public var canPlace: Bool {
        state == .surfaceFound
    }

    public var showsFootprint: Bool {
        state == .surfaceFound
    }

    public var showsTank: Bool {
        state == .placed || (state == .trackingInterrupted && stateBeforeInterruption == .placed)
    }

    public var canAdjustPlacement: Bool {
        showsTank
    }

    public mutating func send(_ event: ARPlacementEvent) {
        switch event {
        case .start(let arSupported):
            stateBeforeInterruption = nil
            state = arSupported ? .searchingForSurface : .unsupported

        case .cameraAuthorization(let granted):
            guard state != .unsupported else { return }
            if !granted {
                stateBeforeInterruption = nil
                state = .cameraDenied
            } else if state == .cameraDenied {
                state = .searchingForSurface
            }

        case .planeDetected:
            if state == .searchingForSurface {
                state = .surfaceFound
            } else if state == .trackingInterrupted, stateBeforeInterruption == .searchingForSurface {
                stateBeforeInterruption = .surfaceFound
            }

        case .tapPlace:
            if state == .surfaceFound {
                state = .placed
            }

        case .reposition, .reset:
            if showsTank {
                if state == .trackingInterrupted {
                    stateBeforeInterruption = .surfaceFound
                } else {
                    state = .surfaceFound
                }
            }

        case .trackingInterrupted:
            switch state {
            case .searchingForSurface, .surfaceFound, .placed:
                stateBeforeInterruption = state
                state = .trackingInterrupted
            case .unsupported, .cameraDenied, .trackingInterrupted:
                break
            }

        case .trackingRecovered:
            if state == .trackingInterrupted {
                state = stateBeforeInterruption ?? .searchingForSurface
                stateBeforeInterruption = nil
            }
        }
    }
}

public enum ARCameraTrackingSample: Equatable, Sendable {
    case notAvailable
    case initializing
    case relocalizing
    case excessiveMotion
    case insufficientFeatures
    case limitedUnknown
    case normal
}

public struct ARTrackingMonitor: Equatable, Sendable {
    public private(set) var hasAcquiredNormalTracking = false

    public init() {}

    public mutating func event(for sample: ARCameraTrackingSample) -> ARPlacementEvent? {
        switch sample {
        case .normal:
            hasAcquiredNormalTracking = true
            return .trackingRecovered
        case .notAvailable, .initializing:
            return hasAcquiredNormalTracking ? .trackingInterrupted : nil
        case .relocalizing, .excessiveMotion, .insufficientFeatures, .limitedUnknown:
            return .trackingInterrupted
        }
    }
}
