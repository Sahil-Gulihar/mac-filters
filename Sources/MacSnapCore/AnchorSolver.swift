import Foundation

/// Converts normalized, y-up Vision landmarks into pixel-space, y-down
/// anchors. This is the only place in MacSnap where the vertical flip
/// happens.
public struct AnchorSolver: Sendable {
    /// How far above the eye line `faceTop` sits, in interocular units.
    /// Tuned so a crown or ear overlay pinned with origin [0.5, 1.0]
    /// lands on the hairline rather than the forehead.
    public static let faceTopRise = 0.6

    public init() {}

    public func solve(_ observation: FaceObservation, imageSize: ImageSize) -> AnchorSet {
        let w = Double(imageSize.width)
        let h = Double(imageSize.height)

        func toPixels(_ p: Vec2) -> Vec2 {
            Vec2(x: p.x * w, y: (1.0 - p.y) * h)
        }

        let rawLeft = toPixels(observation.leftEye)
        let rawRight = toPixels(observation.rightEye)
        // Screen-left / screen-right, regardless of how the adapter labelled them.
        let leftEye = rawLeft.x <= rawRight.x ? rawLeft : rawRight
        let rightEye = rawLeft.x <= rawRight.x ? rawRight : rawLeft
        let noseTip = toPixels(observation.noseTip)
        let chin = toPixels(observation.chin)

        let eyeMid = Vec2(x: (leftEye.x + rightEye.x) / 2,
                          y: (leftEye.y + rightEye.y) / 2)
        let faceScale = leftEye.distance(to: rightEye)

        // In y-down space, a right eye that is higher on screen has a
        // smaller y, so the eye vector's y is negative and the angle is
        // positive counter-clockwise.
        let eyeVector = Vec2(x: rightEye.x - leftEye.x, y: rightEye.y - leftEye.y)
        let headRoll = -eyeVector.angle

        // The head's own up axis, rotated by headRoll, in y-down space.
        let up = Vec2(x: -sin(headRoll), y: -cos(headRoll))
        let faceTop = eyeMid + up * (faceScale * Self.faceTopRise)

        let mouthCenter: Vec2
        if observation.outerLips.isEmpty {
            // Fall back to two-thirds of the way from nose to chin.
            mouthCenter = noseTip + (chin - noseTip) * (2.0 / 3.0)
        } else {
            let sum = observation.outerLips.reduce(Vec2.zero) { $0 + toPixels($1) }
            mouthCenter = sum * (1.0 / Double(observation.outerLips.count))
        }

        let faceCenter = Vec2(x: (eyeMid.x + chin.x) / 2, y: (eyeMid.y + chin.y) / 2)

        return AnchorSet(
            points: [
                .leftEye: leftEye,
                .rightEye: rightEye,
                .noseTip: noseTip,
                .chin: chin,
                .mouthCenter: mouthCenter,
                .faceCenter: faceCenter,
                .faceTop: faceTop
            ],
            headRoll: headRoll,
            faceScale: faceScale
        )
    }

    /// Picks the face to track. Largest by bounding-box area, with
    /// hysteresis so a marginally larger second face cannot cause the
    /// overlay to flicker between subjects.
    ///
    /// - Parameter hysteresis: a rival must be this many times larger
    ///   than the previously tracked face to take over.
    public static func selectPrimary(from observations: [FaceObservation],
                                     previous: FaceObservation?,
                                     hysteresis: Double = 1.15) -> FaceObservation? {
        guard let largest = observations.max(by: { $0.boundingBox.area < $1.boundingBox.area })
        else { return nil }

        guard let previous else { return largest }

        let match = observations.max(by: {
            $0.boundingBox.intersectionOverUnion(with: previous.boundingBox)
            < $1.boundingBox.intersectionOverUnion(with: previous.boundingBox)
        })
        let iou = match.map { $0.boundingBox.intersectionOverUnion(with: previous.boundingBox) } ?? 0
        guard let match, iou >= 0.3 else { return largest }

        return largest.boundingBox.area > match.boundingBox.area * hysteresis
            ? largest
            : match
    }
}
