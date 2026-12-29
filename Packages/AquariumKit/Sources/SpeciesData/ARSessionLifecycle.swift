public enum ARSessionDesired: Equatable, Sendable {
    case running
    case stopped
}

public enum ARSessionActual: Equatable, Sendable {
    case stopped
    case starting
    case running
    case cameraDenied
}

public enum ARSessionRunOutcome: Equatable, Sendable {
    case running
    case cameraDenied
    case unsupported
}

@MainActor
public protocol ARSessionDriving: AnyObject {
    func run() async -> ARSessionRunOutcome
    func pause() async
}

@MainActor
public final class ARSessionCoordinator {
    public private(set) var desired: ARSessionDesired = .stopped
    public private(set) var actual: ARSessionActual = .stopped
    public private(set) var generation = 0
    public private(set) var machine = ARPlacementMachine()
    public private(set) var hasPlacement = false

    private let driver: any ARSessionDriving
    public var isARSupported = true
    private var continuation: AsyncStream<Command>.Continuation?
    private var consumer: Task<Void, Never>?
    private var issued = 0
    private var finished = 0

    public init(driver: any ARSessionDriving) {
        self.driver = driver
        let (stream, continuation) = AsyncStream.makeStream(of: Command.self)
        self.continuation = continuation
        consumer = Task { @MainActor [weak self] in
            for await command in stream {
                guard let self else { return }
                if Task.isCancelled { return }
                await self.handle(command)
                self.finished += 1
            }
        }
    }

    deinit {
        continuation?.finish()
        consumer?.cancel()
    }

    public func requestStart() {
        if desired == .running, actual == .running || actual == .starting {
            return
        }
        generation += 1
        desired = .running
        enqueue(.start(generation))
    }

    public func requestStop() {
        generation += 1
        desired = .stopped
        enqueue(.stop(generation))
    }

    public func requestCameraDenied() {
        generation += 1
        desired = .stopped
        enqueue(.deny(generation))
    }

    public func notePlacement() {
        hasPlacement = true
    }

    public func clearPlacement() {
        hasPlacement = false
    }

    public func applyPlacementEvent(_ event: ARPlacementEvent) {
        machine.send(event)
    }

    public func waitUntilIdle() async {
        while finished < issued {
            await Task.yield()
        }
    }

    private func enqueue(_ command: Command) {
        issued += 1
        continuation?.yield(command)
    }

    private func handle(_ command: Command) async {
        switch command {
        case .start(let commandGeneration):
            await performStart(commandGeneration)
        case .stop(let commandGeneration):
            await performStop(commandGeneration)
        case .deny(let commandGeneration):
            await denyCamera(commandGeneration)
        }
    }

    private func performStart(_ commandGeneration: Int) async {
        guard commandGeneration == generation, desired == .running else { return }

        actual = .starting
        machine = ARPlacementMachine()
        hasPlacement = false
        machine.send(.start(arSupported: isARSupported))
        guard isARSupported else {
            actual = .stopped
            desired = .stopped
            return
        }

        let outcome = await driver.run()
        guard commandGeneration == generation, desired == .running else { return }

        switch outcome {
        case .running:
            guard finishStart(commandGeneration) else { return }
            machine.send(.cameraAuthorization(granted: true))
        case .cameraDenied:
            guard failStart(commandGeneration) else { return }
            await denyCamera(commandGeneration)
        case .unsupported:
            guard failStart(commandGeneration) else { return }
            machine.send(.start(arSupported: false))
            actual = .stopped
            desired = .stopped
        }
    }

    private func performStop(_ commandGeneration: Int) async {
        await driver.pause()
        guard commandGeneration == generation, desired == .stopped else { return }
        hasPlacement = false
        machine = ARPlacementMachine()
        actual = .stopped
    }

    @discardableResult
    public func finishStart(_ commandGeneration: Int) -> Bool {
        guard commandGeneration == generation, desired == .running else { return false }
        actual = .running
        return true
    }

    @discardableResult
    public func failStart(_ commandGeneration: Int) -> Bool {
        guard commandGeneration == generation else { return false }
        actual = .stopped
        return true
    }

    private func denyCamera(_ commandGeneration: Int) async {
        await driver.pause()
        guard commandGeneration == generation else { return }
        hasPlacement = false
        if machine.state == .searchingForSurface || machine.state == .placed || machine.state == .surfaceFound || machine.state == .trackingInterrupted {
            machine.send(.cameraAuthorization(granted: false))
        } else if machine.state != .cameraDenied {
            machine.send(.start(arSupported: true))
            machine.send(.cameraAuthorization(granted: false))
        }
        actual = .cameraDenied
        desired = .stopped
    }

    private enum Command: Sendable {
        case start(Int)
        case stop(Int)
        case deny(Int)
    }
}
