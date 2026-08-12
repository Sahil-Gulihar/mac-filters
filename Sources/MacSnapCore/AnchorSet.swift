import Foundation

/// Solved anchors in **pixels, origin top-left, y down** — image and
/// texture space, ready for the renderer.
public struct AnchorSet: Sendable, Equatable {
    public var points: [Anchor: Vec2]
    /// Radians, positive counter-clockwise in y-down space.
    public var headRoll: Double
    /// Interocular distance in pixels. All manifest `width` values are
    /// multiples of this.
    public var faceScale: Double

    public init(points: [Anchor: Vec2], headRoll: Double, faceScale: Double) {
        self.points = points
        self.headRoll = headRoll
        self.faceScale = faceScale
    }

    public subscript(anchor: Anchor) -> Vec2 {
        points[anchor] ?? .zero
    }
}
