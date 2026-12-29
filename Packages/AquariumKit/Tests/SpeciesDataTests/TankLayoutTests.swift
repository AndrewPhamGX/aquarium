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
}
