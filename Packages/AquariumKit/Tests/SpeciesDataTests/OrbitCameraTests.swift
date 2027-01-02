import Testing
@testable import SpeciesData

struct OrbitCameraTests {
    @Test func pitchClampKeepsTheCameraAboveTheFloorClearance() throws {
        let tank = try Tank.twentyGallonHigh()
        var camera = OrbitCamera.start(for: tank)
        camera.pitch = -1.2
        camera.clamp(to: tank)
        let floor = OrbitCamera.floorYMeters(for: tank) + OrbitCamera.floorClearanceMeters
        #expect(camera.position.y + 1e-12 >= floor)
        #expect(camera.pitch + 1e-12 >= OrbitCamera.minimumPitch(distance: camera.distance, tank: tank))
    }

    @Test func pitchClampKeepsTheCameraFromFlippingOverTheTop() throws {
        let tank = try Tank.twentyGallonHigh()
        var camera = OrbitCamera.start(for: tank)
        camera.pitch = .pi
        camera.clamp(to: tank)
        #expect(camera.pitch <= OrbitCamera.maxPitch + 1e-12)
        #expect(camera.pitch < .pi / 2)
        #expect(camera.position.y > camera.target.y)
    }

    @Test func zoomClampKeepsDistanceBetweenTheWallMarginAndTheMax() throws {
        let tank = try Tank.twentyGallonHigh()
        var camera = OrbitCamera.start(for: tank)
        camera.distance = 0.01
        camera.clamp(to: tank)
        #expect(camera.distance + 1e-12 >= OrbitCamera.minimumDistance(for: tank))

        camera.distance = 40
        camera.clamp(to: tank)
        #expect(camera.distance <= OrbitCamera.maximumDistance(for: tank) + 1e-12)
    }

    @Test func startCameraIsCloserThanTheOldPoseAndFillsAboutSeventyPercent() throws {
        let tank = try Tank.twentyGallonHigh()
        let camera = OrbitCamera.start(for: tank)
        let oldTargetY = TankLayout.meters(fromInches: tank.heightIn) * 0.45
        let oldDistance = (0.85 * 0.85 + (0.55 - oldTargetY) * (0.55 - oldTargetY) + 1.05 * 1.05).squareRoot()
        #expect(camera.distance < oldDistance)
        #expect(camera.distance + 1e-12 >= OrbitCamera.minimumDistance(for: tank))
        #expect(abs(OrbitCamera.floorFillFraction(for: tank, camera: camera) - OrbitCamera.startFloorFill) <= 0.02)
        #expect(camera.position.y > OrbitCamera.floorYMeters(for: tank) + OrbitCamera.floorClearanceMeters)
    }
}
