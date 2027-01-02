import Foundation
import Testing
@testable import SpeciesData

struct OrbitCameraTests {
    @Test func pitchClampKeepsTheDrawnCameraAboveTheFloorClearance() throws {
        let tank = try Tank.twentyGallonHigh()
        var camera = OrbitCamera.start(for: tank)
        camera.pitch = -1.2
        camera.clamp(to: tank)
        let floor = OrbitCamera.floorYMeters(for: tank) + OrbitCamera.floorClearanceMeters
        #expect(camera.position(for: tank).y + 1e-12 >= floor)
        #expect(camera.drawnPitch(for: tank) + 1e-12 >= OrbitCamera.minimumPitch(distance: camera.distance, tank: tank))
        #expect(camera.userPitch == -1.2)
    }

    @Test func pitchClampKeepsTheCameraFromFlippingOverTheTop() throws {
        let tank = try Tank.twentyGallonHigh()
        var camera = OrbitCamera.start(for: tank)
        camera.pitch = .pi
        camera.clamp(to: tank)
        #expect(camera.drawnPitch(for: tank) <= OrbitCamera.maxPitch + 1e-12)
        #expect(camera.drawnPitch(for: tank) < .pi / 2)
        #expect(camera.position(for: tank).y > camera.target.y)
    }

    @Test func zoomingOutThenBackInRestoresTheChosenPitch() throws {
        let tank = try Tank.twentyGallonHigh()
        var camera = OrbitCamera.start(for: tank)
        let startDistance = camera.distance
        let nearFloor = OrbitCamera.minimumPitch(distance: camera.distance, tank: tank) + 0.02
        camera.orbit(deltaYaw: 0, deltaPitch: nearFloor - camera.userPitch, tank: tank)
        let chosen = camera.userPitch
        #expect(abs(camera.drawnPitch(for: tank) - chosen) <= 1e-12)

        camera.zoom(scale: 0.2, tank: tank)
        #expect(camera.distance > startDistance)
        #expect(camera.userPitch == chosen)
        #expect(camera.drawnPitch(for: tank) > chosen + 1e-6)
        #expect(camera.drawnPitch(for: tank) + 1e-12 >= OrbitCamera.minimumPitch(distance: camera.distance, tank: tank))

        camera.distance = startDistance
        camera.clamp(to: tank)
        #expect(abs(camera.drawnPitch(for: tank) - chosen) <= 1e-12)
        #expect(camera.userPitch == chosen)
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

    @Test func portraitStartViewFitsFiveTenAndTwentyGallonTanks() throws {
        let tanks = [
            try Tank.fiveGallon(),
            try Tank(name: "10 gal", lengthIn: 20, widthIn: 10, heightIn: 12, waterType: .freshwater),
            try Tank.twentyGallonHigh(),
        ]
        let aspect = 9.0 / 19.5
        for tank in tanks {
            let camera = OrbitCamera.start(for: tank)
            let projection = projectedTank(camera: camera, tank: tank, aspect: aspect)
            #expect(projection.cornersVisible)
            #expect(projection.widthFraction <= 0.84 + 1e-9)
            #expect(projection.heightFraction <= 0.84 + 1e-9)
            let unclamped = OrbitCamera.unclampedStartDistance(for: tank)
            let minimum = OrbitCamera.minimumDistance(for: tank)
            if unclamped + 1e-9 < minimum {
                #expect(abs(camera.distance - minimum) <= 1e-9)
            } else {
                #expect(projection.widthFraction >= 0.82 - 1e-9)
            }
        }
    }

    @Test func tallTankStartViewFitsProjectedWidthAndHeightWithEveryCornerVisible() throws {
        let tank = try Tank(name: "tall", lengthIn: 6, widthIn: 6, heightIn: 48, waterType: .freshwater)
        let camera = OrbitCamera.start(for: tank)
        let projection = projectedTank(camera: camera, tank: tank, aspect: 9.0 / 19.5)
        #expect(projection.cornersVisible)
        #expect(projection.widthFraction <= 0.84 + 1e-9)
        #expect(projection.heightFraction <= 0.84 + 1e-9)
        #expect(camera.distance + 1e-9 >= OrbitCamera.minimumDistance(for: tank))
        #expect(camera.distance <= OrbitCamera.maximumDistance(for: tank) + 1e-9)
    }

    @Test func projectedWidthFractionFailsWhenEveryCornerIsBehindTheCamera() throws {
        let tank = try Tank.twentyGallonHigh()
        var camera = OrbitCamera.start(for: tank)
        camera.distance = 0.001
        camera.clamp(to: tank)
        let behind = OrbitCamera(
            yaw: camera.yaw,
            pitch: camera.drawnPitch(for: tank),
            distance: camera.distance,
            target: camera.target
        )
        let eye = behind.position
        let away = OrbitCamera(
            yaw: behind.yaw + .pi,
            pitch: behind.pitch,
            distance: behind.distance,
            target: eye
        )
        #expect(OrbitCamera.projectedWidthFraction(camera: away, tank: tank, aspect: 9.0 / 19.5) >= 2)
    }

    private func projectedTank(camera: OrbitCamera, tank: Tank, aspect: Double) -> (widthFraction: Double, heightFraction: Double, cornersVisible: Bool) {
        let length = TankLayout.meters(fromInches: tank.lengthIn)
        let width = TankLayout.meters(fromInches: tank.widthIn)
        let height = TankLayout.meters(fromInches: tank.heightIn)
        let corners = [
            SurfaceVec3(x: -length / 2, y: 0, z: -width / 2),
            SurfaceVec3(x: length / 2, y: 0, z: -width / 2),
            SurfaceVec3(x: -length / 2, y: 0, z: width / 2),
            SurfaceVec3(x: length / 2, y: 0, z: width / 2),
            SurfaceVec3(x: -length / 2, y: height, z: -width / 2),
            SurfaceVec3(x: length / 2, y: height, z: -width / 2),
            SurfaceVec3(x: -length / 2, y: height, z: width / 2),
            SurfaceVec3(x: length / 2, y: height, z: width / 2),
        ]
        let eye = camera.position(for: tank)
        let forward = (camera.target - eye).normalized()
        let right = forward.cross(SurfaceVec3(x: 0, y: 1, z: 0)).normalized()
        let up = right.cross(forward)
        let halfHorizontal = tan(atan(tan(60.0 * .pi / 360) * aspect))
        let halfVertical = tan(60.0 * .pi / 360)
        var minX = Double.infinity
        var maxX = -Double.infinity
        var minY = Double.infinity
        var maxY = -Double.infinity
        for corner in corners {
            let relative = corner - eye
            let depth = relative.dot(forward)
            guard depth > 1e-6 else { return (2, 2, false) }
            let ndcX = relative.dot(right) / depth / halfHorizontal
            let ndcY = relative.dot(up) / depth / halfVertical
            minX = min(minX, ndcX)
            maxX = max(maxX, ndcX)
            minY = min(minY, ndcY)
            maxY = max(maxY, ndcY)
        }
        let visible = minX >= -1 && maxX <= 1 && minY >= -1 && maxY <= 1
        return ((maxX - minX) / 2, (maxY - minY) / 2, visible)
    }
}
