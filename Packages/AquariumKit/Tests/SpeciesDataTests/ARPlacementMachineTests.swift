import Testing
@testable import SpeciesData

struct ARPlacementMachineTests {
    @Test func unsupportedDeviceStaysUnsupported() {
        var machine = ARPlacementMachine()
        machine.send(.start(arSupported: false))
        #expect(machine.state == .unsupported)
        machine.send(.tapPlace)
        #expect(machine.state == .unsupported)
    }

    @Test func deniedCameraBlocksPlacement() {
        var machine = ARPlacementMachine()
        machine.send(.start(arSupported: true))
        machine.send(.cameraAuthorization(granted: false))
        #expect(machine.state == .cameraDenied)
        machine.send(.planeDetected)
        machine.send(.tapPlace)
        #expect(machine.state == .cameraDenied)
    }

    @Test func cameraDeniedThenGrantedReturnsToSearching() {
        var machine = ARPlacementMachine()
        machine.send(.start(arSupported: true))
        machine.send(.cameraAuthorization(granted: false))
        #expect(machine.state == .cameraDenied)

        machine.send(.cameraAuthorization(granted: true))
        #expect(machine.state == .searchingForSurface)

        machine.send(.planeDetected)
        machine.send(.tapPlace)
        #expect(machine.state == .placed)
    }

    @Test func tapPlacesOnlyAfterAHorizontalSurfaceIsFound() {
        var machine = ARPlacementMachine()
        machine.send(.start(arSupported: true))
        machine.send(.cameraAuthorization(granted: true))
        #expect(machine.state == .searchingForSurface)

        machine.send(.tapPlace)
        #expect(machine.state == .searchingForSurface)

        machine.send(.planeDetected)
        #expect(machine.state == .surfaceFound)

        machine.send(.tapPlace)
        #expect(machine.state == .placed)
    }

    @Test func resetRemovesTheTankAndAllowsPlacingAgain() {
        var machine = ARPlacementMachine()
        machine.send(.start(arSupported: true))
        machine.send(.cameraAuthorization(granted: true))
        machine.send(.planeDetected)
        machine.send(.tapPlace)
        #expect(machine.state == .placed)

        machine.send(.reset)
        #expect(machine.state == .surfaceFound)
        #expect(machine.showsTank == false)

        machine.send(.tapPlace)
        #expect(machine.state == .placed)
        #expect(machine.showsTank == true)
    }

    @Test func repositionReturnsToSurfaceFoundWhenAPlaneIsStillVisible() {
        var machine = ARPlacementMachine()
        machine.send(.start(arSupported: true))
        machine.send(.cameraAuthorization(granted: true))
        machine.send(.planeDetected)
        machine.send(.tapPlace)

        machine.send(.reposition)
        #expect(machine.state == .surfaceFound)
        #expect(machine.showsTank == false)
    }

    @Test func trackingInterruptionShowsStatusAndThenRecovers() {
        var machine = ARPlacementMachine()
        machine.send(.start(arSupported: true))
        machine.send(.cameraAuthorization(granted: true))
        machine.send(.planeDetected)
        machine.send(.tapPlace)
        #expect(machine.state == .placed)

        machine.send(.trackingInterrupted)
        #expect(machine.state == .trackingInterrupted)
        #expect(machine.showsTank == true)

        machine.send(.trackingRecovered)
        #expect(machine.state == .placed)
        #expect(machine.showsTank == true)
    }

    @Test func resetDuringInterruptionClearsTheTankAndAllowsPlacingAfterRecovery() {
        var machine = placedMachine()
        machine.send(.trackingInterrupted)
        #expect(machine.showsTank == true)

        machine.send(.reset)
        #expect(machine.showsTank == false)
        #expect(machine.state == .surfaceFound || machine.state == .trackingInterrupted)

        machine.send(.trackingRecovered)
        #expect(machine.showsTank == false)
        #expect(machine.canPlace == true)

        machine.send(.tapPlace)
        #expect(machine.state == .placed)
        #expect(machine.showsTank == true)
    }

    @Test func repositionDuringInterruptionClearsTheTankAndAllowsPlacingAfterRecovery() {
        var machine = placedMachine()
        machine.send(.trackingInterrupted)

        machine.send(.reposition)
        #expect(machine.showsTank == false)

        machine.send(.trackingRecovered)
        #expect(machine.showsTank == false)
        #expect(machine.canPlace == true)

        machine.send(.tapPlace)
        #expect(machine.state == .placed)
        #expect(machine.showsTank == true)
    }

    @Test func interruptionWhileSearchingRecoversToSearching() {
        var machine = ARPlacementMachine()
        machine.send(.start(arSupported: true))
        machine.send(.cameraAuthorization(granted: true))
        #expect(machine.state == .searchingForSurface)

        machine.send(.trackingInterrupted)
        #expect(machine.state == .trackingInterrupted)
        #expect(machine.showsTank == false)

        machine.send(.trackingRecovered)
        #expect(machine.state == .searchingForSurface)
    }

    @Test func interruptionAfterSurfaceFoundRecoversToSurfaceFound() {
        var machine = ARPlacementMachine()
        machine.send(.start(arSupported: true))
        machine.send(.cameraAuthorization(granted: true))
        machine.send(.planeDetected)
        #expect(machine.state == .surfaceFound)

        machine.send(.trackingInterrupted)
        #expect(machine.state == .trackingInterrupted)

        machine.send(.trackingRecovered)
        #expect(machine.state == .surfaceFound)
        #expect(machine.canPlace == true)
    }

    private func placedMachine() -> ARPlacementMachine {
        var machine = ARPlacementMachine()
        machine.send(.start(arSupported: true))
        machine.send(.cameraAuthorization(granted: true))
        machine.send(.planeDetected)
        machine.send(.tapPlace)
        return machine
    }
}

struct ARTrackingMonitorTests {
    @Test func startupNotAvailableDoesNotInterrupt() {
        var monitor = ARTrackingMonitor()
        #expect(monitor.event(for: .notAvailable) == nil)
    }

    @Test func startupInitializingDoesNotInterrupt() {
        var monitor = ARTrackingMonitor()
        #expect(monitor.event(for: .initializing) == nil)
    }

    @Test func afterNormalTrackingNotAvailableInterruptsAndNormalRecovers() {
        var monitor = ARTrackingMonitor()
        #expect(monitor.event(for: .initializing) == nil)
        #expect(monitor.event(for: .normal) == .trackingRecovered)
        #expect(monitor.event(for: .notAvailable) == .trackingInterrupted)
        #expect(monitor.event(for: .normal) == .trackingRecovered)
    }

    @Test func excessiveMotionInterruptsAfterTrackingHasStarted() {
        var monitor = ARTrackingMonitor()
        _ = monitor.event(for: .normal)
        #expect(monitor.event(for: .excessiveMotion) == .trackingInterrupted)
    }
}
