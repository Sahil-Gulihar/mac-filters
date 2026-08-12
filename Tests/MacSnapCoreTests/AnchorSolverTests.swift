import Testing
import Foundation
@testable import MacSnapCore

/// A level face centred in a 1000x1000 image. Vision coords: y up.
/// Eyes at y = 0.6, 200px apart. Nose at 0.5, chin at 0.35.
private func levelFace() -> FaceObservation {
    FaceObservation(
        boundingBox: BoundingBox(x: 0.3, y: 0.3, width: 0.4, height: 0.4),
        leftEye: Vec2(x: 0.4, y: 0.6),
        rightEye: Vec2(x: 0.6, y: 0.6),
        noseTip: Vec2(x: 0.5, y: 0.5),
        outerLips: [Vec2(x: 0.45, y: 0.42), Vec2(x: 0.55, y: 0.42)],
        chin: Vec2(x: 0.5, y: 0.35))
}

private let size = ImageSize(width: 1000, height: 1000)

@Test func flipsYIntoTopLeftPixelSpace() {
    let set = AnchorSolver().solve(levelFace(), imageSize: size)
    // Vision y = 0.6 (up) -> pixel y = (1 - 0.6) * 1000 = 400 (down).
    #expect(set[.leftEye].y == 400)
    #expect(set[.noseTip].y == 500)
    #expect(set[.chin].y == 650)
}

@Test func convertsXToPixelsWithoutFlipping() {
    let set = AnchorSolver().solve(levelFace(), imageSize: size)
    #expect(set[.leftEye].x == 400)
    #expect(set[.rightEye].x == 600)
}

@Test func faceScaleIsInterocularDistanceInPixels() {
    let set = AnchorSolver().solve(levelFace(), imageSize: size)
    #expect(abs(set.faceScale - 200) < 1e-9)
}

@Test func faceScaleAccountsForNonSquareImages() {
    // Same normalized eye positions, image twice as wide as it is tall.
    let set = AnchorSolver().solve(levelFace(), imageSize: ImageSize(width: 2000, height: 1000))
    #expect(abs(set.faceScale - 400) < 1e-9)
}

@Test func headRollIsZeroForLevelFace() {
    let set = AnchorSolver().solve(levelFace(), imageSize: size)
    #expect(abs(set.headRoll) < 1e-9)
}

@Test func headRollIsPositiveWhenRightEyeIsHigherOnScreen() {
    var face = levelFace()
    // Raise the right eye in Vision space (y up) -> higher on screen.
    face.rightEye = Vec2(x: 0.6, y: 0.7)
    let set = AnchorSolver().solve(face, imageSize: size)
    #expect(set.headRoll > 0)
    #expect(abs(set.headRoll - atan2(100.0, 200.0)) < 1e-9)
}

@Test func faceCenterIsMidpointOfEyesAndChin() {
    let set = AnchorSolver().solve(levelFace(), imageSize: size)
    #expect(set[.faceCenter].x == 500)
    // Eye midpoint pixel y = 400, chin = 650, centre = 525.
    #expect(set[.faceCenter].y == 525)
}

@Test func faceTopSitsAboveEyesByFaceScale() {
    let set = AnchorSolver().solve(levelFace(), imageSize: size)
    #expect(set[.faceTop].x == 500)
    // Eye midpoint 400, minus 0.6 * faceScale (200) = 280.
    #expect(abs(set[.faceTop].y - 280) < 1e-9)
}

@Test func faceTopRotatesWithHeadRoll() {
    var face = levelFace()
    face.rightEye = Vec2(x: 0.6, y: 0.7)
    let set = AnchorSolver().solve(face, imageSize: size)
    // With the head rolled, faceTop must not be directly above the eye
    // midpoint; it moves along the head's own up axis.
    #expect(set[.faceTop].x != 500)
}

@Test func mouthCenterAveragesOuterLips() {
    let set = AnchorSolver().solve(levelFace(), imageSize: size)
    #expect(set[.mouthCenter].x == 500)
    #expect(abs(set[.mouthCenter].y - 580) < 1e-9)
}

@Test func selectsLargestFace() {
    let small = FaceObservation(
        boundingBox: BoundingBox(x: 0, y: 0, width: 0.1, height: 0.1),
        leftEye: .zero, rightEye: .zero, noseTip: .zero, outerLips: [], chin: .zero)
    let large = levelFace()
    let picked = AnchorSolver.selectPrimary(from: [small, large], previous: nil)
    #expect(picked == large)
}

@Test func hysteresisKeepsPreviousFaceWhenRivalIsOnlyMarginallyLarger() {
    let previous = FaceObservation(
        boundingBox: BoundingBox(x: 0, y: 0, width: 0.40, height: 0.40),
        leftEye: .zero, rightEye: .zero, noseTip: .zero, outerLips: [], chin: .zero)
    let rival = FaceObservation(
        boundingBox: BoundingBox(x: 0.5, y: 0, width: 0.42, height: 0.42),
        leftEye: .zero, rightEye: .zero, noseTip: .zero, outerLips: [], chin: .zero)
    let picked = AnchorSolver.selectPrimary(from: [previous, rival], previous: previous)
    #expect(picked == previous)
}

@Test func hysteresisYieldsWhenRivalIsClearlyLarger() {
    let previous = FaceObservation(
        boundingBox: BoundingBox(x: 0, y: 0, width: 0.20, height: 0.20),
        leftEye: .zero, rightEye: .zero, noseTip: .zero, outerLips: [], chin: .zero)
    let rival = FaceObservation(
        boundingBox: BoundingBox(x: 0.5, y: 0, width: 0.60, height: 0.60),
        leftEye: .zero, rightEye: .zero, noseTip: .zero, outerLips: [], chin: .zero)
    let picked = AnchorSolver.selectPrimary(from: [previous, rival], previous: previous)
    #expect(picked == rival)
}

@Test func returnsNilWhenNoFaces() {
    #expect(AnchorSolver.selectPrimary(from: [], previous: nil) == nil)
}

@Test func swappedEyeLabelsStillProduceLevelHeadRoll() {
    // Vision's anatomical left sits on the right of an unmirrored frame.
    // The solver must not report a 180° roll for a level face.
    var face = levelFace()
    swap(&face.leftEye, &face.rightEye)
    let set = AnchorSolver().solve(face, imageSize: size)
    #expect(abs(set.headRoll) < 1e-9)
    #expect(set[.leftEye].x < set[.rightEye].x)
    #expect(set[.leftEye].x == 400)
}

@Test func selectPrimaryMatchesPreviousByOverlapNotEquality() {
    let previous = FaceObservation(
        boundingBox: BoundingBox(x: 0.60, y: 0.60, width: 0.30, height: 0.30),
        leftEye: .zero, rightEye: .zero, noseTip: Vec2(x: 0.1, y: 0.1),
        outerLips: [], chin: .zero)
    let moved = FaceObservation(
        boundingBox: BoundingBox(x: 0.62, y: 0.58, width: 0.30, height: 0.30),
        leftEye: .zero, rightEye: .zero, noseTip: Vec2(x: 0.2, y: 0.2),
        outerLips: [], chin: .zero)
    // Marginally larger and on the other side of the frame. Equality
    // matching would miss `previous` (it is not in the array) and pick
    // this stranger as `largest`. IoU matching must keep `moved`.
    let stranger = FaceObservation(
        boundingBox: BoundingBox(x: 0.00, y: 0.00, width: 0.31, height: 0.31),
        leftEye: .zero, rightEye: .zero, noseTip: .zero, outerLips: [], chin: .zero)
    #expect(previous != moved)
    let picked = AnchorSolver.selectPrimary(
        from: [moved, stranger], previous: previous)
    #expect(picked == moved)
}
