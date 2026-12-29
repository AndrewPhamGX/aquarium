import Foundation
import Testing
@testable import SpeciesData

struct ShrimpFullMatrixTests {
    @Test func fullMotionMatrix() throws {
        guard ProcessInfo.processInfo.environment["SHRIMP_FULL_MATRIX"] == "1" else { return }
        let tank = try Tank.twentyGallonHigh(stock: [])
        let twenty = try Tank.twentyGallonHigh(stock: [])
        for fps in [15.0, 30.0, 60.0, 120.0] {
            for seed: UInt64 in [1, 7, 42, 99] {
                let stats = simulate(count: 10, tank: tank, lengthIn: 1.25, look: nil, seed: seed, fps: fps, seconds: 180)
                report(stats, label: "matrix fps \(Int(fps)) seed \(seed)")
                #expect(stats.idle >= 0.55 && stats.idle <= 0.75)
                #expect(stats.walk >= 0.22 && stats.walk <= 0.40)
                #expect(stats.flicksPerShrimpPerMinute >= 0.6 && stats.flicksPerShrimpPerMinute <= 2.4)
                #expect(stats.maxJump <= 0.1)
                if fps >= 60 {
                    #expect(stats.maxRotation <= 15 * .pi / 180 + 1e-6)
                }
                #expect(stats.maxPenetration <= 1e-4)
                #expect(stats.maxFloat <= 0.01)
                #expect(stats.stuck == 0)
                #expect(stats.glassSamples == 0)
            }
        }
        let cherries = simulate(count: 30, tank: twenty, lengthIn: 1.25, look: nil, seed: 7, fps: 30, seconds: 180)
        report(cherries, label: "matrix 30 cherry seed 7")
        #expect(cherries.stuck == 0)
        #expect(cherries.maxPenetration <= 1e-4)
    }
}
