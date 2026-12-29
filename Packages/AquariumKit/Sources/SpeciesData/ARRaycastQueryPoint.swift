import Foundation

public enum ARRaycastQueryPointMode: String, Equatable, Sendable {
    case normalizedView
    case cameraImage
}

public enum ARRaycastQueryPoint {
    /// Flip to `.normalizedView` if edge taps miss on device.
    /// Apple's web docs describe `raycastQuery(from:)` as a normalized UI point.
    /// The ARKit header describes the same point as normalized captured-image space.
    public static let shippedMode: ARRaycastQueryPointMode = .cameraImage

    public static func queryPoint(
        viewPoint: CGPoint,
        viewSize: CGSize,
        mode: ARRaycastQueryPointMode,
        imageToView: ARAffineTransform?
    ) -> CGPoint? {
        guard viewSize.width > 0, viewSize.height > 0 else { return nil }
        let viewNormalized = CGPoint(
            x: viewPoint.x / viewSize.width,
            y: viewPoint.y / viewSize.height
        )
        switch mode {
        case .normalizedView:
            return viewNormalized
        case .cameraImage:
            guard let imageToView, let viewToImage = imageToView.inverted() else { return nil }
            return viewToImage.applying(viewNormalized)
        }
    }
}

public struct ARAffineTransform: Equatable, Sendable {
    public var a: Double
    public var b: Double
    public var c: Double
    public var d: Double
    public var tx: Double
    public var ty: Double

    public init(a: Double, b: Double, c: Double, d: Double, tx: Double, ty: Double) {
        self.a = a
        self.b = b
        self.c = c
        self.d = d
        self.tx = tx
        self.ty = ty
    }

    public static let identity = ARAffineTransform(a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0)

    public func applying(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: a * Double(point.x) + c * Double(point.y) + tx,
            y: b * Double(point.x) + d * Double(point.y) + ty
        )
    }

    public func inverted() -> ARAffineTransform? {
        let determinant = a * d - b * c
        guard determinant != 0 else { return nil }
        return ARAffineTransform(
            a: d / determinant,
            b: -b / determinant,
            c: -c / determinant,
            d: a / determinant,
            tx: (c * ty - d * tx) / determinant,
            ty: (b * tx - a * ty) / determinant
        )
    }

    /// Portrait aspect-fill map from normalized landscape image space to normalized view space.
    /// Matches the documented display-transform role: rotate the camera image upright and crop to fill the view.
    public static func portraitAspectFill(imageSize: CGSize, viewSize: CGSize) -> ARAffineTransform {
        let rotatedWidth = Double(imageSize.height)
        let rotatedHeight = Double(imageSize.width)
        let scale = max(Double(viewSize.width) / rotatedWidth, Double(viewSize.height) / rotatedHeight)
        let filledWidth = rotatedWidth * scale
        let filledHeight = rotatedHeight * scale
        let cropX = (filledWidth - Double(viewSize.width)) / 2
        let cropY = (filledHeight - Double(viewSize.height)) / 2

        // Image (u, v) -> rotated pixels (v * imageHeight, (1 - u) * imageWidth), then aspect-fill into the view.
        // viewX = (v * rotatedWidth * scale - cropX) / viewWidth
        // viewY = ((1 - u) * rotatedHeight * scale - cropY) / viewHeight
        let viewWidth = Double(viewSize.width)
        let viewHeight = Double(viewSize.height)
        return ARAffineTransform(
            a: 0,
            b: -(rotatedHeight * scale) / viewHeight,
            c: (rotatedWidth * scale) / viewWidth,
            d: 0,
            tx: -cropX / viewWidth,
            ty: (rotatedHeight * scale - cropY) / viewHeight
        )
    }
}
