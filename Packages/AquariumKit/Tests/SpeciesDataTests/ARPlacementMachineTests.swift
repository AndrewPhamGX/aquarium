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

        machine.send(.tapPlace)
        #expect(machine.state == .placed)
    }

    @Test func repositionReturnsToSurfaceFoundWhenAPlaneIsStillVisible() {
        var machine = ARPlacementMachine()
        machine.send(.start(arSupported: true))
        machine.send(.cameraAuthorization(granted: true))
        machine.send(.planeDetected)
        machine.send(.tapPlace)

        machine.send(.reposition)
        #expect(machine.state == .surfaceFound)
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

        machine.send(.trackingRecovered)
        #expect(machine.state == .placed)
    }
}
