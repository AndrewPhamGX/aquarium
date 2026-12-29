import Testing
@testable import SpeciesData

@MainActor
final class FakeARSessionDriver: ARSessionDriving {
    private(set) var runCount = 0
    private(set) var pauseCount = 0
    private(set) var isPaused = true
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

    func pause() async {
        pauseCount += 1
        if holdPauses {
            await withCheckedContinuation { continuation in
                pauseWaiters.append(continuation)
            }
        }
        isPaused = true
    }

    func finishOldestRun(_ outcome: ARSessionRunOutcome) {
        guard !runWaiters.isEmpty else { return }
        runWaiters.removeFirst().resume(returning: outcome)
    }

    func finishNewestRun(_ outcome: ARSessionRunOutcome) {
        guard !runWaiters.isEmpty else { return }
        runWaiters.removeLast().resume(returning: outcome)
    }

    func finishOldestPause() {
        guard !pauseWaiters.isEmpty else { return }
        pauseWaiters.removeFirst().resume()
    }

    func finishNewestPause() {
        guard !pauseWaiters.isEmpty else { return }
        pauseWaiters.removeLast().resume()
    }

    var pendingRunCount: Int { runWaiters.count }
    var pendingPauseCount: Int { pauseWaiters.count }
}

@MainActor
struct ARSessionLifecycleTests {
    @Test func startStopStartKeepsTheSecondSessionWhenTheFirstStartFinishesLast() async {
        let driver = FakeARSessionDriver()
        let coordinator = ARSessionCoordinator(driver: driver)

        coordinator.requestStart()
        await waitUntil { driver.pendingRunCount == 1 }
        coordinator.requestStop()
        coordinator.requestStart()

        driver.finishOldestRun(.running)
        await waitUntil { driver.pauseCount == 1 && driver.pendingRunCount == 1 }
        driver.finishOldestRun(.running)
        await coordinator.waitUntilIdle()

        #expect(coordinator.desired == .running)
        #expect(coordinator.actual == .running)
        #expect(coordinator.machine.state == .searchingForSurface)
        #expect(driver.isPaused == false)
        #expect(driver.runCount == 2)
    }

    @Test func lateDenialFromAnOlderStartDoesNotOverrideANewerStart() async {
        let driver = FakeARSessionDriver()
        let coordinator = ARSessionCoordinator(driver: driver)

        coordinator.requestStart()
        await waitUntil { driver.pendingRunCount == 1 }
        coordinator.requestStop()
        coordinator.requestStart()

        driver.finishOldestRun(.cameraDenied)
        await waitUntil { driver.pauseCount >= 1 }
        if driver.pendingRunCount == 0 {
            await waitUntil { driver.pendingRunCount == 1 }
        }
        driver.finishOldestRun(.running)
        await coordinator.waitUntilIdle()

        #expect(coordinator.desired == .running)
        #expect(coordinator.actual == .running)
        #expect(coordinator.machine.state != .cameraDenied)
        #expect(driver.isPaused == false)
    }

    @Test func overlappingStopsThenStartEndsRunning() async {
        let driver = FakeARSessionDriver()
        driver.holdPauses = true
        let coordinator = ARSessionCoordinator(driver: driver)

        coordinator.requestStart()
        await waitUntil { driver.pendingRunCount == 1 }
        driver.finishOldestRun(.running)
        await coordinator.waitUntilIdle()
        #expect(coordinator.actual == .running)

        coordinator.requestStop()
        coordinator.requestStop()
        coordinator.requestStart()

        await waitUntil { driver.pendingPauseCount == 1 }
        driver.finishNewestPause()
        await waitUntil { driver.pendingPauseCount == 1 || driver.pendingRunCount == 1 }
        if driver.pendingPauseCount == 1 {
            driver.finishOldestPause()
        }
        await waitUntil { driver.pendingRunCount == 1 }
        driver.finishOldestRun(.running)
        await coordinator.waitUntilIdle()

        #expect(coordinator.desired == .running)
        #expect(coordinator.actual == .running)
        #expect(driver.isPaused == false)
    }

    @Test func disappearThenImmediateReappearEndsRunningAndClearsPlacement() async {
        let driver = FakeARSessionDriver()
        driver.holdRuns = false
        let coordinator = ARSessionCoordinator(driver: driver)

        coordinator.requestStart()
        await coordinator.waitUntilIdle()
        coordinator.notePlacement()
        coordinator.applyPlacementEvent(.planeDetected)
        coordinator.applyPlacementEvent(.tapPlace)
        #expect(coordinator.machine.state == .placed)
        #expect(coordinator.hasPlacement == true)

        coordinator.requestStop()
        coordinator.requestStart()
        await coordinator.waitUntilIdle()

        #expect(coordinator.desired == .running)
        #expect(coordinator.actual == .running)
        #expect(coordinator.hasPlacement == false)
        #expect(coordinator.machine.state == .searchingForSurface)
        #expect(coordinator.machine.showsTank == false)
    }

    @Test func firstPromptDenialPausesTheSessionAndClearsPlacement() async {
        let driver = FakeARSessionDriver()
        let coordinator = ARSessionCoordinator(driver: driver)

        coordinator.requestStart()
        await waitUntil { driver.pendingRunCount == 1 }
        coordinator.notePlacement()
        driver.finishOldestRun(.cameraDenied)
        await coordinator.waitUntilIdle()

        #expect(coordinator.actual == .cameraDenied)
        #expect(coordinator.machine.state == .cameraDenied)
        #expect(coordinator.hasPlacement == false)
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
}

@MainActor
private func waitUntil(_ condition: @escaping () -> Bool) async {
    for _ in 0..<200 {
        if condition() { return }
        await Task.yield()
    }
}
