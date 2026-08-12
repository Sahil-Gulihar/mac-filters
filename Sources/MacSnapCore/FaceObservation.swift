import Foundation

/// Normalized rectangle, origin bottom-left, y up — Vision's convention.
public struct BoundingBox: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var area: Double { width * height }

    /// Used to recognise "the same face" across frames. Landmark equality
    /// cannot do this — Vision jitters every point every frame.
    public func intersectionOverUnion(with other: BoundingBox) -> Double {
        let x1 = max(x, other.x)
        let y1 = max(y, other.y)
        let x2 = min(x + width, other.x + other.width)
        let y2 = min(y + height, other.y + other.height)
        let intersection = max(0, x2 - x1) * max(0, y2 - y1)
        let union = area + other.area - intersection
        guard union > 0 else { return 0 }
        return intersection / union
    }
}

/// Pixel dimensions of the frame the observation was made against.
public struct ImageSize: Sendable, Equatable {
    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }
}

/// Vision-free landmark input. The extension adapts `VNFaceObservation`
/// into this so `MacSnapCore` never imports Vision and every test can
/// hand-write a face.
///
/// All points are normalized [0,1] with origin bottom-left, y up.
/// `leftEye` and `rightEye` are the eyes as they appear in the image
/// (smaller x = left). Vision's anatomical labels are the opposite on an
/// unmirrored camera; the extension adapter remaps, and the solver sorts
/// by x as a backstop so a level face cannot come out at headRoll = ±π.
public struct FaceObservation: Sendable, Equatable {
    public var boundingBox: BoundingBox
    public var leftEye: Vec2
    public var rightEye: Vec2
    public var noseTip: Vec2
    public var outerLips: [Vec2]
    public var chin: Vec2

    public init(boundingBox: BoundingBox,
                leftEye: Vec2,
                rightEye: Vec2,
                noseTip: Vec2,
                outerLips: [Vec2],
                chin: Vec2) {
        self.boundingBox = boundingBox
        self.leftEye = leftEye
        self.rightEye = rightEye
        self.noseTip = noseTip
        self.outerLips = outerLips
        self.chin = chin
    }
}
