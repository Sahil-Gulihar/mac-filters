import Foundation

/// The 2D pose of one overlay, in the same pixel / y-down space as `AnchorSet`.
public struct OverlayQuad: Sendable, Equatable {
    public var center: Vec2
    public var size: Vec2
    public var rotation: Double

    public init(center: Vec2, size: Vec2, rotation: Double) {
        self.center = center
        self.size = size
        self.rotation = rotation
    }
}

/// Places a `LayerSpec` onto a solved `AnchorSet`.
///
/// `imageSize` is the overlay PNG. The camera frame size is already baked
/// into the anchors.
public enum OverlayPlacer {
    public static func place(_ layer: LayerSpec,
                             in anchors: AnchorSet,
                             imageSize: ImageSize) -> OverlayQuad {
        let width = layer.width * anchors.faceScale
        let height = width * Double(imageSize.height) / Double(imageSize.width)
        let rotation = layer.rotate == .headRoll ? anchors.headRoll : 0

        // Vector from the origin point to the image centre, in quad pixels.
        var local = Vec2(
            x: (0.5 - layer.origin.x) * width,
            y: (0.5 - layer.origin.y) * height)
        if let offset = layer.offset {
            local = local + Vec2(x: offset.x * anchors.faceScale,
                                 y: offset.y * anchors.faceScale)
        }

        return OverlayQuad(
            center: anchors[layer.anchor] + rotate(local, by: rotation),
            size: Vec2(x: width, y: height),
            rotation: rotation)
    }

    /// Positive angle is counter-clockwise in y-down space — same as `headRoll`.
    private static func rotate(_ v: Vec2, by theta: Double) -> Vec2 {
        let c = cos(theta)
        let s = sin(theta)
        return Vec2(x: v.x * c + v.y * s, y: -v.x * s + v.y * c)
    }
}
