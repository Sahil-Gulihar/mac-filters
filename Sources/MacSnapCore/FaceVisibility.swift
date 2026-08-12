import Foundation

/// Drives overlay alpha as the tracked face comes and goes.
///
/// Overlays fade rather than switching: freezing them in place reads as
/// broken, and cutting them instantly reads as flicker. The LUT is
/// deliberately not governed by this — colour grading does not depend on
/// a face, and dropping it would be far more jarring than losing the ears.
public struct FaceVisibility: Sendable {
    private let fadeOut: Double
    private let fadeIn: Double
    private var alpha: Double = 0
    private var lastTimestamp: Double?

    public init(fadeOut: Double = 0.300, fadeIn: Double = 0.150) {
        self.fadeOut = fadeOut
        self.fadeIn = fadeIn
    }

    public var overlayAlpha: Double { alpha }

    @discardableResult
    public mutating func update(facePresent: Bool, timestamp: Double) -> Double {
        defer { lastTimestamp = timestamp }

        guard let last = lastTimestamp else { return alpha }

        // A clock that went backwards means a discontinuity, not elapsed
        // time. Hold the current alpha rather than jumping.
        let dt = timestamp - last
        guard dt > 0 else { return alpha }

        let duration = facePresent ? fadeIn : fadeOut
        let step = duration > 0 ? dt / duration : 1.0
        alpha += facePresent ? step : -step
        alpha = min(1.0, max(0.0, alpha))
        return alpha
    }

    public mutating func reset() {
        alpha = 0
        lastTimestamp = nil
    }
}
