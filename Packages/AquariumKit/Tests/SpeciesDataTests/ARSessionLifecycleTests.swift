import Testing
@testable import SpeciesData

@MainActor
final class FakeARSessionDriver: ARSessionDriving {
    private(set) var runCount = 0
    private(set) var pauseCount = 0
    var isPaused = true
    private var runWaiters: [CheckedContinuation<ARSessionRunOutcome, Never>] = []
    private var pauseWaiters: [CheckedContinuation<Void, Never>] = []
    var holdRuns = true
    var holdPauses = false
    var nextOutcome: ARSessionRunOutcome = .running

    func run() async -> ARSessionRunOutcome {
        runCount += 1
        isPaused = false
        if !holdRuns {
            return nextOutcome
        }
        return await withCheckedContinuation { continuation in
            runWaiters.append(continuation)
        }
    }

    func pauseNow() {
        pauseCount += 1
        isPaused = true
    }

    func finishPause() async {
        if holdPauses {
            await withCheckedContinuation { continuation in
                pauseWaiters.append(continuation)
            }
        }
    }

    func finishOldestRun(_ outcome: ARSessionRunOutcome) {
        guard !runWaiters.isEmpty else { return }
        runWaiters.removeFirst().resume(returning: outcome)
    }

    func finishOldestPause() {
        guard !pauseWaiters.isEmpty else { return }
        pauseWaiters.removeFirst().resume()
    }

    var pendingRunCount: Int { runWaiters.count }
    var pendingPauseCount: Int { pauseWaiters.count }
}

@MainActor
struct ARSessionLifecycleTests {
    @Test func queuedStartStopStartEndsWithTheSecondSessionRunning() async throws {
        let driver = FakeARSessionDriver()
        let coordinator = ARSessionCoordinator(driver: driver)

        coordinator.requestStart()
        try await waitUntil { driver.pendingRunCount == 1 }
        coordinator.requestStop()
        coordinator.requestStart()

        driver.finishOldestRun(.running)
        try await waitUntil { driver.pendingRunCount == 1 }
        driver.finishOldestRun(.running)
        await coordinator.waitUntilIdle()

        #expect(coordinator.desired == .running)
        #expect(coordinator.actual == .running)
        #expect(coordinator.machine.state == .searchingForSurface)
        #expect(driver.isPaused == false)
        #expect(driver.runCount == 2)
    }

    @Test func olderStartDenialDoesNotOverrideANewerStart() async throws {
        let driver = FakeARSessionDriver()
        let coordinator = ARSessionCoordinator(driver: driver)

        coordinator.requestStart()
        try await waitUntil { driver.pendingRunCount == 1 }
        coordinator.requestStop()
        coordinator.requestStart()

        driver.finishOldestRun(.cameraDenied)
        try await waitUntil { driver.pendingRunCount == 1 }
        driver.finishOldestRun(.running)
        await coordinator.waitUntilIdle()

        #expect(coordinator.desired == .running)
        #expect(coordinator.actual == .running)
        #expect(coordinator.machine.state != .cameraDenied)
        #expect(driver.isPaused == false)
    }

    @Test func twoStopsThenStartEndsRunning() async throws {
        let driver = FakeARSessionDriver()
        driver.holdPauses = true
        let coordinator = ARSessionCoordinator(driver: driver)

        coordinator.requestStart()
        try await waitUntil { driver.pendingRunCount == 1 }
        driver.finishOldestRun(.running)
        await coordinator.waitUntilIdle()
        #expect(coordinator.actual == .running)

        coordinator.requestStop()
        coordinator.requestStop()
        coordinator.requestStart()

        try await waitUntil { driver.pendingPauseCount == 1 }
        driver.finishOldestPause()
        try await waitUntil { driver.pendingPauseCount == 1 }
        driver.finishOldestPause()
        try await waitUntil { driver.pendingRunCount == 1 }
        driver.finishOldestRun(.running)
        await coordinator.waitUntilIdle()

        #expect(coordinator.desired == .running)
        #expect(coordinator.actual == .running)
        #expect(driver.isPaused == false)
    }

    @Test func disappearThenImmediateReappearEndsRunningAndResetsTheMachine() async {
        let driver = FakeARSessionDriver()
        driver.holdRuns = false
        let coordinator = ARSessionCoordinator(driver: driver)

        coordinator.requestStart()
        await coordinator.waitUntilIdle()
        coordinator.applyPlacementEvent(.planeDetected)
        coordinator.applyPlacementEvent(.tapPlace)
        #expect(coordinator.machine.state == .placed)

        coordinator.requestStop()
        #expect(coordinator.machine.showsTank == false)
        coordinator.requestStart()
        await coordinator.waitUntilIdle()

        #expect(coordinator.desired == .running)
        #expect(coordinator.actual == .running)
        #expect(coordinator.machine.state == .searchingForSurface)
        #expect(coordinator.machine.showsTank == false)
    }

    @Test func firstPromptDenialPausesTheSessionAndSetsCameraDenied() async throws {
        let driver = FakeARSessionDriver()
        let coordinator = ARSessionCoordinator(driver: driver)

        coordinator.requestStart()
        try await waitUntil { driver.pendingRunCount == 1 }
        driver.finishOldestRun(.cameraDenied)
        await coordinator.waitUntilIdle()

        #expect(coordinator.actual == .cameraDenied)
        #expect(coordinator.machine.state == .cameraDenied)
        #expect(driver.isPaused == true)
        #expect(driver.pauseCount >= 1)
    }

    @Test func placedTankSurvivesADuplicateStart() async {
        let driver = FakeARSessionDriver()
        driver.holdRuns = false
        let coordinator = ARSessionCoordinator(driver: driver)

        coordinator.requestStart()
        await coordinator.waitUntilIdle()
        coordinator.applyPlacementEvent(.planeDetected)
        coordinator.applyPlacementEvent(.tapPlace)
        #expect(coordinator.machine.state == .placed)

        coordinator.requestStart()
        await coordinator.waitUntilIdle()

        #expect(coordinator.machine.state == .placed)
        #expect(coordinator.machine.showsTank == true)
        #expect(coordinator.actual == .running)
        #expect(driver.runCount == 1)
    }

    @Test func releasingTheCoordinatorAfterStopLeavesTheSessionPaused() async {
        let driver = FakeARSessionDriver()
        driver.holdRuns = false
        var coordinator: ARSessionCoordinator? = ARSessionCoordinator(driver: driver)
        weak var weakCoordinator = coordinator

        coordinator?.requestStart()
        await coordinator?.waitUntilIdle()
        coordinator?.requestStop()
        await coordinator?.waitUntilIdle()
        coordinator = nil
        for _ in 0..<20 {
            await Task.yield()
        }

        #expect(weakCoordinator == nil)
        #expect(driver.isPaused == true)
        #expect(driver.pauseCount >= 1)
    }

    @Test func stopPausesTheRunningSession() async throws {
        let driver = FakeARSessionDriver()
        driver.holdRuns = false
        let coordinator = ARSessionCoordinator(driver: driver)

        coordinator.requestStart()
        await coordinator.waitUntilIdle()
        coordinator.requestStop()
        await coordinator.waitUntilIdle()

        #expect(driver.pauseCount >= 1)
        #expect(driver.isPaused == true)
        #expect(coordinator.actual == .stopped)
    }

    @Test func unsupportedStartPublishesWithoutAFrameTick() async {
        let driver = FakeARSessionDriver()
        let coordinator = ARSessionCoordinator(driver: driver)
        coordinator.isARSupported = false
        var published: [ARPlacementState] = []
        coordinator.onChange = { published.append(coordinator.machine.state) }

        coordinator.requestStart()
        await coordinator.waitUntilIdle()

        #expect(published.contains(.unsupported))
        #expect(coordinator.machine.state == .unsupported)
        #expect(driver.runCount == 0)
    }

    @Test func alreadyDeniedStartPublishesWithoutAFrameTick() async {
        let driver = FakeARSessionDriver()
        driver.holdRuns = false
        driver.nextOutcome = .cameraDenied
        let coordinator = ARSessionCoordinator(driver: driver)
        var published: [ARPlacementState] = []
        coordinator.onChange = { published.append(coordinator.machine.state) }

        coordinator.requestStart()
        await coordinator.waitUntilIdle()

        #expect(published.contains(.cameraDenied))
        #expect(coordinator.machine.state == .cameraDenied)
        #expect(driver.isPaused == true)
    }

    @Test func deniedThenRegrantPublishesSearchingWithoutAFrameTick() async {
        let driver = FakeARSessionDriver()
        driver.holdRuns = false
        driver.nextOutcome = .cameraDenied
        let coordinator = ARSessionCoordinator(driver: driver)
        var published: [ARPlacementState] = []
        coordinator.onChange = { published.append(coordinator.machine.state) }

        coordinator.requestStart()
        await coordinator.waitUntilIdle()
        #expect(coordinator.machine.state == .cameraDenied)

        driver.nextOutcome = .running
        coordinator.requestStart()
        await coordinator.waitUntilIdle()

        #expect(published.contains(.searchingForSurface))
        #expect(coordinator.machine.state == .searchingForSurface)
        #expect(coordinator.actual == .running)
    }

    @Test func stopDuringAnInFlightRunPausesAgainWhenTheRunFinishes() async throws {
        let driver = FakeARSessionDriver()
        let coordinator = ARSessionCoordinator(driver: driver)

        coordinator.requestStart()
        try await waitUntil { driver.pendingRunCount == 1 }
        coordinator.requestStop()
        #expect(driver.isPaused == true)

        driver.isPaused = false
        driver.finishOldestRun(.running)
        await coordinator.waitUntilIdle()

        #expect(coordinator.desired == .stopped)
        #expect(driver.isPaused == true)
        #expect(coordinator.machine.showsTank == false)
    }
}

@MainActor
private func waitUntil(_ condition: @escaping () -> Bool) async throws {
    for _ in 0..<200 {
        if condition() { return }
        await Task.yield()
    }
    Issue.record("Condition was not met before the wait limit.")
    throw WaitTimeout()
}

private struct WaitTimeout: Error {}
