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
}

@MainActor
public protocol ARSessionDriving: AnyObject {
    func run() async -> ARSessionRunOutcome
    func pauseNow()
    func finishPause() async
}

@MainActor
public final class ARSessionCoordinator {
    public private(set) var desired: ARSessionDesired = .stopped
    public private(set) var actual: ARSessionActual = .stopped
    public private(set) var generation = 0
    public private(set) var machine = ARPlacementMachine()
    public var isARSupported = true
    public var onChange: (() -> Void)?

    private let driver: any ARSessionDriving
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
        driver.pauseNow()
        machine = ARPlacementMachine()
        publish()
        enqueue(.stop(generation))
    }

    public func requestCameraDenied() {
        generation += 1
        desired = .stopped
        driver.pauseNow()
        enqueue(.deny(generation))
    }

    public func applyPlacementEvent(_ event: ARPlacementEvent) {
        let previous = machine
        machine.send(event)
        if machine != previous {
            onChange?()
        }
    }

    deinit {
        continuation?.finish()
        consumer?.cancel()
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
        machine.send(.start(arSupported: isARSupported))
        publish()
        guard isARSupported else {
            actual = .stopped
            desired = .stopped
            return
        }

        let outcome = await driver.run()
        guard commandGeneration == generation, desired == .running else {
            if desired != .running {
                driver.pauseNow()
            }
            return
        }

        switch outcome {
        case .running:
            actual = .running
            machine.send(.cameraAuthorization(granted: true))
            publish()
        case .cameraDenied:
            await denyCamera(commandGeneration)
        }
    }

    private func performStop(_ commandGeneration: Int) async {
        await driver.finishPause()
        guard commandGeneration == generation, desired == .stopped else { return }
        machine = ARPlacementMachine()
        actual = .stopped
        publish()
    }

    private func denyCamera(_ commandGeneration: Int) async {
        driver.pauseNow()
        await driver.finishPause()
        guard commandGeneration == generation else { return }
        machine = ARPlacementMachine()
        machine.send(.start(arSupported: true))
        machine.send(.cameraAuthorization(granted: false))
        actual = .cameraDenied
        desired = .stopped
        publish()
    }

    private func publish() {
        onChange?()
    }

    private enum Command: Sendable {
        case start(Int)
        case stop(Int)
        case deny(Int)
    }
}
