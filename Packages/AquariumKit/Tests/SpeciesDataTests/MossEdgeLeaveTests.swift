import Foundation
import Testing
@testable import SpeciesData

struct MossEdgeLeaveTests {
    @Test func shrimpStartingAtMossSixOClockLeavesWithoutSpinningInPlace() throws {
        let tank = try Tank.twentyGallonHigh(stock: [])
        let moss = MossClump.starter
        let window = 30.0
        for seed: UInt64 in [1, 7] {
            var colony = ShrimpColony(
                count: 1,
                tank: tank,
                lengthIn: 1.25,
                locomotion: .crawl,
                moss: moss,
                seed: seed
            )
            colony.placeForTesting(index: 0, x: moss.x, z: moss.z + moss.radius)
            let start = colony.poses[0]
            #expect(moss.radialDistance(x: start.x, z: start.z) <= moss.radius + 1e-9)

            let dt = 1.0 / 60.0
            let frames = Int((window * 60).rounded())
            var origin = start.feet
            var spin = 0.0
            var lastOrientation = start.orientation
            var leftAt: Double?
            var maxSpinWhileStill = 0.0
            for frame in 0..<frames {
                colony.step(deltaTime: dt)
                let pose = colony.poses[0]
                spin += lastOrientation.angle(to: pose.orientation)
                lastOrientation = pose.orientation
                if pose.feet.distance(to: origin) >= 0.05 {
                    origin = pose.feet
                    spin = 0
                    if leftAt == nil, start.feet.distance(to: pose.feet) >= 0.05 {
                        leftAt = Double(frame + 1) * dt
                    }
                } else {
                    maxSpinWhileStill = max(maxSpinWhileStill, spin)
                }
            }
            #expect(leftAt != nil)
            #expect(maxSpinWhileStill < .pi)
        }
    }
}
