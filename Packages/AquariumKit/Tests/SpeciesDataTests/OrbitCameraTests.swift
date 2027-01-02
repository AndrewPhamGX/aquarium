import Foundation
import Testing
@testable import SpeciesData

struct OrbitCameraTests {
    @Test func pitchClampKeepsTheDrawnCameraAboveTheFloorClearance() throws {
        let tank = try Tank.twentyGallonHigh()
        var camera = OrbitCamera.start(for: tank)
        camera.orbit(deltaYaw: 0, deltaPitch: -2, tank: tank)
        let floor = OrbitCamera.floorYMeters(for: tank) + OrbitCamera.floorClearanceMeters
        let minPitch = OrbitCamera.minimumPitch(distance: camera.distance, tank: tank)
        #expect(camera.position(for: tank).y + 1e-12 >= floor)
        #expect(camera.drawnPitch(for: tank) + 1e-12 >= minPitch)
        #expect(abs(camera.userPitch - minPitch) <= 1e-12)
    }

    @Test func draggingUpAfterTheFloorClampRaisesTheDrawnPitch() throws {
        let tank = try Tank.twentyGallonHigh()
        var camera = OrbitCamera.start(for: tank)
        camera.orbit(deltaYaw: 0, deltaPitch: -2, tank: tank)
        let floorPitch = camera.drawnPitch(for: tank)
        camera.orbit(deltaYaw: 0, deltaPitch: 0.05, tank: tank)
        #expect(camera.drawnPitch(for: tank) > floorPitch + 1e-6)
    }

    @Test func pitchClampKeepsTheCameraFromFlippingOverTheTop() throws {
        let tank = try Tank.twentyGallonHigh()
        var camera = OrbitCamera.start(for: tank)
        camera.orbit(deltaYaw: 0, deltaPitch: .pi, tank: tank)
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

        camera.zoom(scale: camera.distance / startDistance, tank: tank)
        #expect(abs(camera.distance - startDistance) <= 1e-9)
        #expect(abs(camera.drawnPitch(for: tank) - chosen) <= 1e-12)
        #expect(camera.userPitch == chosen)
    }

    @Test func sidewaysDragThatDriftsOffAxisKeepsPitchLocked() throws {
        let tank = try Tank.twentyGallonHigh()
        var camera = OrbitCamera.start(for: tank)
        let startDistance = camera.distance
        let nearFloor = OrbitCamera.minimumPitch(distance: camera.distance, tank: tank) + 0.02
        camera.orbit(deltaYaw: 0, deltaPitch: nearFloor - camera.userPitch, tank: tank)
        let chosen = camera.userPitch
        camera.zoom(scale: 0.2, tank: tank)
        #expect(camera.drawnPitch(for: tank) > chosen + 1e-6)

        var lock = DragAxisLock()
        let drawn = camera.drawnPitch(for: tank)
        let frames = [(8.0, 0.4), (7.0, 1.2), (6.0, 1.8), (5.0, 2.2)]
        for (dx, dy) in frames {
            let pitch = lock.pitchDelta(dx: dx, dy: dy)
            camera.orbit(deltaYaw: -dx * 0.01, deltaPitch: pitch * 0.01, tank: tank)
            #expect(camera.userPitch == chosen)
            #expect(abs(camera.drawnPitch(for: tank) - drawn) <= 1e-12)
        }

        camera.zoom(scale: camera.distance / startDistance, tank: tank)
        #expect(abs(camera.drawnPitch(for: tank) - chosen) <= 1e-12)
        #expect(camera.userPitch == chosen)
    }

    @Test func upwardDragAtTheFloorRaisesPitchAfterTheAxisDecision() throws {
        let tank = try Tank.twentyGallonHigh()
        var camera = OrbitCamera.start(for: tank)
        camera.orbit(deltaYaw: 0, deltaPitch: -2, tank: tank)
        let floorPitch = camera.drawnPitch(for: tank)
        var lock = DragAxisLock()
        let frames = [(0.4, 4.0), (0.6, 4.0), (0.5, 4.0)]
        for (dx, dy) in frames {
            let pitch = lock.pitchDelta(dx: dx, dy: dy)
            camera.orbit(deltaYaw: -dx * 0.01, deltaPitch: pitch * 0.01, tank: tank)
        }
        #expect(camera.drawnPitch(for: tank) > floorPitch + 1e-6)
    }

    @Test func sidewaysDragAfterZoomOutKeepsTheChosenPitch() throws {
        let tank = try Tank.twentyGallonHigh()
        var camera = OrbitCamera.start(for: tank)
        let startDistance = camera.distance
        let nearFloor = OrbitCamera.minimumPitch(distance: camera.distance, tank: tank) + 0.02
        camera.orbit(deltaYaw: 0, deltaPitch: nearFloor - camera.userPitch, tank: tank)
        let chosen = camera.userPitch

        camera.zoom(scale: 0.2, tank: tank)
        #expect(camera.drawnPitch(for: tank) > chosen + 1e-6)
        camera.orbit(deltaYaw: 0.3, deltaPitch: 0, tank: tank)
        #expect(camera.userPitch == chosen)

        camera.zoom(scale: camera.distance / startDistance, tank: tank)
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
        #expect(projection.heightFraction >= 0.82 - 1e-9)
        #expect(camera.distance + 1e-9 >= OrbitCamera.minimumDistance(for: tank))
        #expect(camera.distance <= OrbitCamera.maximumDistance(for: tank) + 1e-9)
    }

    @Test func projectedWidthFractionFailsWhenACornerIsBehindTheCamera() throws {
        let tank = try Tank.twentyGallonHigh()
        let camera = OrbitCamera(
            yaw: 0,
            pitch: OrbitCamera.startPitch,
            distance: 0.12,
            target: OrbitCamera.lookTarget(for: tank)
        )
        let bounds = TankLayout.outerBoundsMeters(for: tank)
        let eye = camera.position(for: tank)
        let forward = (camera.target - eye).normalized()
        let corners = [
            SurfaceVec3(x: -bounds.length / 2, y: 0, z: -bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: 0, z: -bounds.width / 2),
            SurfaceVec3(x: -bounds.length / 2, y: 0, z: bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: 0, z: bounds.width / 2),
            SurfaceVec3(x: -bounds.length / 2, y: bounds.height, z: -bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: bounds.height, z: -bounds.width / 2),
            SurfaceVec3(x: -bounds.length / 2, y: bounds.height, z: bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: bounds.height, z: bounds.width / 2),
        ]
        let depths = corners.map { ($0 - eye).dot(forward) }
        #expect(depths.contains { $0 <= 1e-6 })
        #expect(depths.contains { $0 > 1e-6 })
        #expect(OrbitCamera.projectedWidthFraction(camera: camera, tank: tank, aspect: 9.0 / 19.5) >= 2)
    }

    private func projectedTank(camera: OrbitCamera, tank: Tank, aspect: Double) -> (widthFraction: Double, heightFraction: Double, cornersVisible: Bool) {
        let bounds = TankLayout.outerBoundsMeters(for: tank)
        let corners = [
            SurfaceVec3(x: -bounds.length / 2, y: 0, z: -bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: 0, z: -bounds.width / 2),
            SurfaceVec3(x: -bounds.length / 2, y: 0, z: bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: 0, z: bounds.width / 2),
            SurfaceVec3(x: -bounds.length / 2, y: bounds.height, z: -bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: bounds.height, z: -bounds.width / 2),
            SurfaceVec3(x: -bounds.length / 2, y: bounds.height, z: bounds.width / 2),
            SurfaceVec3(x: bounds.length / 2, y: bounds.height, z: bounds.width / 2),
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
