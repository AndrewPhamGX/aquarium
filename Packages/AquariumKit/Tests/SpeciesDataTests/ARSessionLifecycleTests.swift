import Testing
@testable import SpeciesData

struct ARSessionLifecycleTests {
    @Test func placedTankSurvivesADuplicateStart() {
        var machine = ARPlacementMachine()
        machine.send(.start(arSupported: true))
        machine.send(.cameraAuthorization(granted: true))
        machine.send(.planeDetected)
        machine.send(.tapPlace)
        #expect(machine.state == .placed)

        var lifecycle = ARSessionLifecycle()
        let first = lifecycle.beginStart()
        #expect(first != nil)
        lifecycle.finishStart()
        #expect(lifecycle.phase == .running)

        let duplicate = lifecycle.beginStart()
        #expect(duplicate == nil)
        #expect(machine.state == .placed)
        #expect(machine.showsTank == true)
    }

    @Test func startIsRejectedWhileAStartIsAlreadyInFlight() {
        var lifecycle = ARSessionLifecycle()
        #expect(lifecycle.beginStart() != nil)
        #expect(lifecycle.phase == .starting)
        #expect(lifecycle.beginStart() == nil)
        #expect(lifecycle.phase == .starting)
    }

    @Test func staleStopDoesNotClearANewerSession() {
        var lifecycle = ARSessionLifecycle()
        let firstStart = lifecycle.beginStart()
        #expect(firstStart != nil)
        lifecycle.finishStart()

        let stopGeneration = lifecycle.beginStop()
        #expect(lifecycle.phase == .idle)

        let secondStart = lifecycle.beginStart()
        #expect(secondStart != nil)
        lifecycle.finishStart()
        #expect(lifecycle.phase == .running)

        #expect(lifecycle.finishStop(stopGeneration) == false)
        #expect(lifecycle.phase == .running)
    }

    @Test func matchingStopClearsTheCurrentSession() {
        var lifecycle = ARSessionLifecycle()
        #expect(lifecycle.beginStart() != nil)
        lifecycle.finishStart()

        let stopGeneration = lifecycle.beginStop()
        #expect(lifecycle.finishStop(stopGeneration) == true)
        #expect(lifecycle.phase == .idle)
    }
}
