import Foundation
import Testing
@testable import SpeciesData

struct ARRaycastQueryPointTests {
    private let viewSize = CGSize(width: 390, height: 844)
    private let imageSize = CGSize(width: 1920, height: 1440)

    @Test func normalizedViewMapsCenterAndCorners() {
        let transform = ARAffineTransform.portraitAspectFill(imageSize: imageSize, viewSize: viewSize)
        let center = ARRaycastQueryPoint.queryPoint(
            viewPoint: CGPoint(x: 195, y: 422),
            viewSize: viewSize,
            mode: .normalizedView,
            imageToView: transform
        )
        #expect(center == CGPoint(x: 0.5, y: 0.5))

        #expect(query(.normalizedView, x: 0, y: 0, transform: transform) == CGPoint(x: 0, y: 0))
        #expect(query(.normalizedView, x: 390, y: 0, transform: transform) == CGPoint(x: 1, y: 0))
        #expect(query(.normalizedView, x: 0, y: 844, transform: transform) == CGPoint(x: 0, y: 1))
        #expect(query(.normalizedView, x: 390, y: 844, transform: transform) == CGPoint(x: 1, y: 1))
        #expect(query(.normalizedView, x: 195, y: 0, transform: transform) == CGPoint(x: 0.5, y: 0))
        #expect(query(.normalizedView, x: 0, y: 422, transform: transform) == CGPoint(x: 0, y: 0.5))
    }

    @Test func cameraImageMapsPortraitCenterEdgesAndCorners() {
        let transform = ARAffineTransform.portraitAspectFill(imageSize: imageSize, viewSize: viewSize)
        #expect(near(query(.cameraImage, x: 195, y: 422, transform: transform), CGPoint(x: 0.5, y: 0.5)))

        let topLeft = query(.cameraImage, x: 0, y: 0, transform: transform)
        let topRight = query(.cameraImage, x: 390, y: 0, transform: transform)
        let bottomLeft = query(.cameraImage, x: 0, y: 844, transform: transform)
        let bottomRight = query(.cameraImage, x: 390, y: 844, transform: transform)
        #expect(near(topLeft, CGPoint(x: 0, y: 0.8080568720379147)))
        #expect(near(topRight, CGPoint(x: 0, y: 0.19194312796208535)))
        #expect(near(bottomLeft, CGPoint(x: 1, y: 0.8080568720379147)))
        #expect(near(bottomRight, CGPoint(x: 1, y: 0.19194312796208535)))

        #expect(near(query(.cameraImage, x: 195, y: 0, transform: transform), CGPoint(x: 0, y: 0.5)))
        #expect(near(query(.cameraImage, x: 195, y: 844, transform: transform), CGPoint(x: 1, y: 0.5)))
        #expect(near(query(.cameraImage, x: 0, y: 422, transform: transform), CGPoint(x: 0.5, y: 0.8080568720379147)))
        #expect(near(query(.cameraImage, x: 390, y: 422, transform: transform), CGPoint(x: 0.5, y: 0.19194312796208535)))
    }

    @Test func shippedModeIsCameraImage() {
        #expect(ARRaycastQueryPoint.shippedMode == .cameraImage)
    }

    private func query(
        _ mode: ARRaycastQueryPointMode,
        x: CGFloat,
        y: CGFloat,
        transform: ARAffineTransform
    ) -> CGPoint? {
        ARRaycastQueryPoint.queryPoint(
            viewPoint: CGPoint(x: x, y: y),
            viewSize: viewSize,
            mode: mode,
            imageToView: transform
        )
    }

    private func near(_ actual: CGPoint?, _ expected: CGPoint) -> Bool {
        guard let actual else { return false }
        return abs(actual.x - expected.x) < 0.000_001 && abs(actual.y - expected.y) < 0.000_001
    }
}

private extension ARAffineTransform {
    static func portraitAspectFill(imageSize: CGSize, viewSize: CGSize) -> ARAffineTransform {
        let rotatedWidth = Double(imageSize.height)
        let rotatedHeight = Double(imageSize.width)
        let scale = max(Double(viewSize.width) / rotatedWidth, Double(viewSize.height) / rotatedHeight)
        let filledWidth = rotatedWidth * scale
        let filledHeight = rotatedHeight * scale
        let cropX = (filledWidth - Double(viewSize.width)) / 2
        let cropY = (filledHeight - Double(viewSize.height)) / 2
        let viewWidth = Double(viewSize.width)
        let viewHeight = Double(viewSize.height)
        return ARAffineTransform(
            a: 0,
            b: (rotatedHeight * scale) / viewHeight,
            c: -(rotatedWidth * scale) / viewWidth,
            d: 0,
            tx: (rotatedWidth * scale - cropX) / viewWidth,
            ty: -cropY / viewHeight
        )
    }
}
