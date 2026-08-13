import CoreGraphics
import Foundation
import MacSnapCore
import Vision

public enum VisionAdapter {
    public static func observation(from face: VNFaceObservation) -> MacSnapCore.FaceObservation? {
        guard let landmarks = face.landmarks,
              let leftRegion = landmarks.leftPupil ?? landmarks.leftEye,
              let rightRegion = landmarks.rightPupil ?? landmarks.rightEye,
              let noseRegion = landmarks.nose,
              let contour = landmarks.faceContour else { return nil }

        let box = face.boundingBox
        func img(_ p: CGPoint) -> Vec2 {
            Vec2(x: Double(box.origin.x + p.x * box.width),
                 y: Double(box.origin.y + p.y * box.height))
        }
        func centroid(_ region: VNFaceLandmarkRegion2D) -> Vec2 {
            let pts = region.normalizedPoints
            let sum = pts.reduce(Vec2.zero) { $0 + img($1) }
            return sum * (1.0 / Double(max(pts.count, 1)))
        }

        let noseTip = img(noseRegion.normalizedPoints.last ?? CGPoint(x: 0.5, y: 0.35))
        let chinPoint = contour.normalizedPoints.min(by: { $0.y < $1.y }).map(img) ?? noseTip
        let lips = (landmarks.outerLips?.normalizedPoints ?? []).map(img)

        return MacSnapCore.FaceObservation(
            boundingBox: BoundingBox(
                x: Double(box.origin.x),
                y: Double(box.origin.y),
                width: Double(box.width),
                height: Double(box.height)),
            leftEye: centroid(leftRegion),
            rightEye: centroid(rightRegion),
            noseTip: noseTip,
            outerLips: lips,
            chin: chinPoint)
    }
}
