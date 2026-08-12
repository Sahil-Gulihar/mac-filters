import Testing
import Foundation
@testable import MacSnapCore

@Test func firstSamplePassesThroughUnchanged() {
    var f = OneEuroFilter()
    #expect(f.filter(42.0, timestamp: 0) == 42.0)
}

@Test func attenuatesJitterAroundAConstantSignal() {
    var f = OneEuroFilter()
    var out: [Double] = []
    // 100 Hz signal of 100.0 with +/-1.0 alternating jitter.
    for i in 0..<60 {
        let noisy = 100.0 + (i % 2 == 0 ? 1.0 : -1.0)
        out.append(f.filter(noisy, timestamp: Double(i) / 100.0))
    }
    let tail = out.suffix(20)
    let spread = (tail.max() ?? 0) - (tail.min() ?? 0)
    // Input spread is 2.0; smoothing must cut it substantially.
    #expect(spread < 0.5)
    for v in tail { #expect(abs(v - 100.0) < 1.0) }
}

@Test func convergesToANewLevel() {
    var f = OneEuroFilter()
    for i in 0..<10 { _ = f.filter(0.0, timestamp: Double(i) / 30.0) }
    var last = 0.0
    for i in 10..<80 { last = f.filter(50.0, timestamp: Double(i) / 30.0) }
    #expect(abs(last - 50.0) < 1.0)
}

@Test func repeatedIdenticalInputEasesRatherThanFreezing() {
    // Simulates detection running on frame 0 and being skipped on 1 and 2:
    // the same measurement is fed three times at successive timestamps.
    var f = OneEuroFilter()
    _ = f.filter(0.0, timestamp: 0.0 / 30.0)
    let a = f.filter(10.0, timestamp: 1.0 / 30.0)
    let b = f.filter(10.0, timestamp: 2.0 / 30.0)
    let c = f.filter(10.0, timestamp: 3.0 / 30.0)
    #expect(a < b)
    #expect(b < c)
    #expect(c < 10.0)
}

@Test func resetClearsHistory() {
    var f = OneEuroFilter()
    _ = f.filter(0.0, timestamp: 0)
    _ = f.filter(100.0, timestamp: 1.0 / 30.0)
    f.reset()
    #expect(f.filter(7.0, timestamp: 2.0 / 30.0) == 7.0)
}

@Test func pointFilterSmoothsBothAxes() {
    var f = OneEuroPointFilter()
    _ = f.filter(Vec2(x: 0, y: 0), timestamp: 0)
    let out = f.filter(Vec2(x: 100, y: 100), timestamp: 1.0 / 30.0)
    #expect(out.x > 0 && out.x < 100)
    #expect(out.x == out.y)
}

@Test func angleFilterDoesNotSpinAcrossPi() {
    var f = OneEuroAngleFilter()
    _ = f.filter(3.10, timestamp: 0)
    // Wraps to just past -pi; the true motion is a small step forward.
    let out = f.filter(-3.10, timestamp: 1.0 / 30.0)
    // A naive filter would swing toward 0. The unwrapped result must stay
    // near the +/-pi boundary.
    #expect(abs(out) > 3.0)
}

@Test func angleFilterOutputStaysInCanonicalRange() {
    var f = OneEuroAngleFilter()
    _ = f.filter(3.10, timestamp: 0)
    for i in 1..<30 {
        let out = f.filter(-3.10, timestamp: Double(i) / 30.0)
        #expect(out >= -Double.pi && out <= Double.pi)
    }
}

@Test func anchorSmootherSmoothsEveryAnchorAndScale() {
    var s = AnchorSmoother()
    let a = AnchorSet(points: [.noseTip: Vec2(x: 0, y: 0)], headRoll: 0, faceScale: 100)
    let b = AnchorSet(points: [.noseTip: Vec2(x: 100, y: 100)], headRoll: 0, faceScale: 200)
    _ = s.smooth(a, timestamp: 0)
    let out = s.smooth(b, timestamp: 1.0 / 30.0)
    #expect(out[.noseTip].x > 0 && out[.noseTip].x < 100)
    #expect(out.faceScale > 100 && out.faceScale < 200)
}
