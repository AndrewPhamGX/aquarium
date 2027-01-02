import Foundation
import Testing
@testable import SpeciesData

struct OrbitCameraTests {
    private static func presets() throws -> [Tank] {
        [try .twentyGallonHigh(), try .fiveGallon()]
    }

    @Test func orbitingDownKeepsTheCameraHalfAnInchAboveTheGravel() throws {
        for tank in try Self.presets() {
            let gravelY = AquariumSurface(tank: tank, moss: nil).gravelY
            for magnification in [1000, 1, 0.001] {
                var camera = OrbitCamera(tank: tank)
                camera.orbit(yawBy: 0, pitchBy: -100)
                camera.zoom(by: magnification)
                #expect(camera.position.y >= gravelY + 0.5)
            }
        }
    }

    @Test func orbitingUpKeepsTheCameraOnTheFrontSide() throws {
        for tank in try Self.presets() {
            var camera = OrbitCamera(tank: tank)
            let startY = camera.position.y
            for _ in 0..<200 {
                camera.orbit(yawBy: 0, pitchBy: 0.05)
                #expect(camera.position.z > 0)
            }
            #expect(camera.position.y > startY)
        }
    }

    @Test func zoomingInStopsHalfAnInchOutsideTheGlassFromEveryDirection() throws {
        for tank in try Self.presets() {
            for yaw in stride(from: -180.0, through: 180, by: 5) {
                for pitch in stride(from: -90.0, through: 90, by: 5) {
                    var camera = OrbitCamera(tank: tank)
                    camera.orbit(yawBy: yaw * .pi / 180, pitchBy: pitch * .pi / 180)
                    camera.zoom(by: 1000)
                    #expect(Self.gapOutsideTank(camera.position, tank) >= 0.5)
                }
            }
        }
    }

    @Test func orbitingAfterZoomingInStaysHalfAnInchOutsideTheGlass() throws {
        for tank in try Self.presets() {
            var camera = OrbitCamera(tank: tank)
            camera.zoom(by: 1000)
            for step in 0..<400 {
                camera.orbit(yawBy: 0.05, pitchBy: step.isMultiple(of: 80) ? -0.3 : 0.01)
                #expect(Self.gapOutsideTank(camera.position, tank) >= 0.5)
            }
        }
    }

    @Test func zoomingOutStopsAtThreeTimesTheLongestSide() throws {
        for tank in try Self.presets() {
            var camera = OrbitCamera(tank: tank)
            camera.zoom(by: 0.001)
            let longest = max(tank.lengthIn, tank.widthIn, tank.heightIn)
            #expect(abs(camera.position.distance(to: camera.target) - 3 * longest) < 1e-9)
        }
    }

    @Test func magnifyingByTwoHalvesTheDistanceInsideTheLimits() throws {
        var camera = OrbitCamera(tank: try .twentyGallonHigh())
        camera.zoom(by: 0.25)
        let far = camera.position.distance(to: camera.target)
        camera.zoom(by: 2)
        #expect(abs(camera.position.distance(to: camera.target) - far / 2) < 1e-9)
    }

    @Test(arguments: [0.46, 0.55, 0.65, 0.75, 1.3])
    func gravelCoversAboutSeventyPercentOfTheStartView(aspect: Double) throws {
        for tank in try Self.presets() {
            let coverage = Self.gravelCoverage(OrbitCamera(tank: tank), tank: tank, aspect: aspect)
            #expect(abs(coverage - 0.7) <= 0.03, "\(tank.name) coverage \(coverage)")
        }
    }

    private static func gapOutsideTank(_ point: SurfaceVec3, _ tank: Tank) -> Double {
        max(abs(point.x) - tank.lengthIn / 2, abs(point.z) - tank.widthIn / 2, point.y - tank.heightIn)
    }

    /// Share of evenly spaced view rays that land on the gravel. `aspect` is view width over height.
    private static func gravelCoverage(_ camera: OrbitCamera, tank: Tank, aspect: Double) -> Double {
        let surface = AquariumSurface(tank: tank, moss: nil)
        let eye = camera.position
        let forward = (camera.target - eye).normalized()
        let right = forward.cross(SurfaceVec3(x: 0, y: 1, z: 0)).normalized()
        let up = right.cross(forward)
        let halfHeight = tan(OrbitCamera.verticalFieldOfViewDegrees * .pi / 360)
        let samples = 200
        var hits = 0
        for column in 0..<samples {
            for row in 0..<samples {
                let across = (2 * (Double(column) + 0.5) / Double(samples) - 1) * halfHeight * aspect
                let along = (2 * (Double(row) + 0.5) / Double(samples) - 1) * halfHeight
                let ray = forward + right * across + up * along
                guard ray.y < 0 else { continue }
                let hit = eye + ray * ((surface.gravelY - eye.y) / ray.y)
                if abs(hit.x) <= surface.innerHalfLength, abs(hit.z) <= surface.innerHalfWidth {
                    hits += 1
                }
            }
        }
        return Double(hits) / Double(samples * samples)
    }
}
