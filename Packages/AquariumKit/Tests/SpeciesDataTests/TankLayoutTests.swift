import Foundation
import Testing
@testable import SpeciesData

struct TankLayoutTests {
    @Test func inchToMeterConversionUsesExactFactor() {
        #expect(TankLayout.meters(fromInches: 1) == 0.0254)
        #expect(abs(TankLayout.meters(fromInches: 24) - 0.6096) < 1e-12)
        #expect(abs(TankLayout.meters(fromInches: 12) - 0.3048) < 1e-12)
        #expect(abs(TankLayout.meters(fromInches: 16) - 0.4064) < 1e-12)
    }

    @Test func twentyGallonHighBoundsMatchSpecifiedMetersWithinOnePercent() throws {
        let tank = try Tank.twentyGallonHigh()
        let bounds = TankLayout.outerBoundsMeters(for: tank)

        #expect(abs(bounds.length - 0.6096) / 0.6096 < 0.01)
        #expect(abs(bounds.width - 0.3048) / 0.3048 < 0.01)
        #expect(abs(bounds.height - 0.4064) / 0.4064 < 0.01)
    }

    @Test func placeholderFishRenderedRearExtentMatchesTailGeometry() {
        let extents = PlaceholderFishGeometry.localExtents(fishLengthIn: 3.0)
        #expect(abs(extents.rear - 1.68) < 1e-12)
        #expect(extents.rear > 1.5)
    }

    @Test func placeholderFishPathStaysInsideGlassForSixtySeconds() throws {
        let tank = try Tank.twentyGallonHigh()
        let fishLengthIn = 3.0
        var time = 0.0
        while time <= 60 {
            let pose = FishSwimPath.pose(at: time, tank: tank, fishLengthIn: fishLengthIn)
            #expect(FishSwimPath.bodyFitsInsideGlass(pose: pose, tank: tank, fishLengthIn: fishLengthIn))
            time += 0.1
        }
    }
}
