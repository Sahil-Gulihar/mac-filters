import Testing
import Foundation
@testable import MacSnapCore

@Test func startsHiddenUntilAFaceAppears() {
    var v = FaceVisibility()
    #expect(v.overlayAlpha == 0)
}

@Test func fadesInOverFadeInDuration() {
    var v = FaceVisibility()
    #expect(v.update(facePresent: true, timestamp: 0) == 0)
    let mid = v.update(facePresent: true, timestamp: 0.075)
    #expect(mid > 0.4 && mid < 0.6)
    #expect(v.update(facePresent: true, timestamp: 0.150) == 1.0)
}

@Test func staysFullyVisibleWhileFacePresent() {
    var v = FaceVisibility()
    _ = v.update(facePresent: true, timestamp: 0)
    _ = v.update(facePresent: true, timestamp: 0.150)
    #expect(v.update(facePresent: true, timestamp: 5.0) == 1.0)
}

@Test func fadesOutOverFadeOutDuration() {
    var v = FaceVisibility()
    _ = v.update(facePresent: true, timestamp: 0)
    _ = v.update(facePresent: true, timestamp: 0.150)
    let mid = v.update(facePresent: false, timestamp: 0.300)
    #expect(mid > 0.4 && mid < 0.6)
    #expect(v.update(facePresent: false, timestamp: 0.450) == 0.0)
}

@Test func briefDropoutReacquiresFromPartialAlphaRatherThanZero() {
    var v = FaceVisibility()
    _ = v.update(facePresent: true, timestamp: 0)
    _ = v.update(facePresent: true, timestamp: 0.150)
    let dipped = v.update(facePresent: false, timestamp: 0.250)
    #expect(dipped > 0.5 && dipped < 1.0)
    let recovering = v.update(facePresent: true, timestamp: 0.300)
    #expect(recovering > dipped)
}

@Test func alphaNeverLeavesUnitRange() {
    var v = FaceVisibility()
    var t = 0.0
    for i in 0..<200 {
        let present = (i / 7) % 2 == 0
        let a = v.update(facePresent: present, timestamp: t)
        #expect(a >= 0 && a <= 1)
        t += 1.0 / 30.0
    }
}

@Test func toleratesNonMonotonicTimestamps() {
    var v = FaceVisibility()
    _ = v.update(facePresent: true, timestamp: 1.0)
    let a = v.update(facePresent: true, timestamp: 0.5)
    #expect(a >= 0 && a <= 1)
}

@Test func resetReturnsToHidden() {
    var v = FaceVisibility()
    _ = v.update(facePresent: true, timestamp: 0)
    _ = v.update(facePresent: true, timestamp: 0.150)
    v.reset()
    #expect(v.overlayAlpha == 0)
}
