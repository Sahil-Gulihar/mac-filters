import Foundation

/// Tuning for the One-Euro filter.
///
/// `minCutoff` sets the floor on responsiveness: lower means smoother and
/// laggier. `beta` scales how much the cutoff opens up with speed: higher
/// means fast movement tracks more tightly at the cost of jitter.
///
/// These defaults are a starting point, to be tuned in Phase 3 against
/// recorded footage.
public struct OneEuroParameters: Sendable, Equatable {
    public var minCutoff: Double
    public var beta: Double
    public var dCutoff: Double

    public init(minCutoff: Double = 1.0, beta: Double = 0.007, dCutoff: Double = 1.0) {
        self.minCutoff = minCutoff
        self.beta = beta
        self.dCutoff = dCutoff
    }

    public static let standard = OneEuroParameters()
}

private struct LowPass {
    private var value: Double?

    mutating func filter(_ x: Double, alpha: Double) -> Double {
        let result = value.map { alpha * x + (1 - alpha) * $0 } ?? x
        value = result
        return result
    }

    var hasValue: Bool { value != nil }

    mutating func reset() { value = nil }
}

private func alpha(cutoff: Double, dt: Double) -> Double {
    let tau = 1.0 / (2 * Double.pi * cutoff)
    return 1.0 / (1.0 + tau / dt)
}

/// Scalar One-Euro filter.
///
/// Evaluate this every frame, including frames where no fresh measurement
/// was produced — feed it the last measurement again. That is what turns
/// throttled detection into smooth motion rather than a visible stutter.
public struct OneEuroFilter: Sendable {
    private let parameters: OneEuroParameters
    private var x = LowPass()
    private var dx = LowPass()
    private var lastValue: Double?
    private var lastTimestamp: Double?

    public init(parameters: OneEuroParameters = .standard) {
        self.parameters = parameters
    }

    public mutating func filter(_ value: Double, timestamp: Double) -> Double {
        defer { lastTimestamp = timestamp; lastValue = value }

        guard let previousTimestamp = lastTimestamp, let previousValue = lastValue else {
            _ = x.filter(value, alpha: 1.0)
            return value
        }

        let dt = timestamp - previousTimestamp
        guard dt > 0 else { return x.filter(value, alpha: 1.0) }

        let derivative = (value - previousValue) / dt
        let smoothedDerivative = dx.filter(derivative,
                                           alpha: alpha(cutoff: parameters.dCutoff, dt: dt))
        let cutoff = parameters.minCutoff + parameters.beta * abs(smoothedDerivative)
        return x.filter(value, alpha: alpha(cutoff: cutoff, dt: dt))
    }

    public mutating func reset() {
        x.reset()
        dx.reset()
        lastValue = nil
        lastTimestamp = nil
    }
}

public struct OneEuroPointFilter: Sendable {
    private var fx: OneEuroFilter
    private var fy: OneEuroFilter

    public init(parameters: OneEuroParameters = .standard) {
        fx = OneEuroFilter(parameters: parameters)
        fy = OneEuroFilter(parameters: parameters)
    }

    public mutating func filter(_ p: Vec2, timestamp: Double) -> Vec2 {
        Vec2(x: fx.filter(p.x, timestamp: timestamp),
             y: fy.filter(p.y, timestamp: timestamp))
    }

    public mutating func reset() {
        fx.reset()
        fy.reset()
    }
}

/// Filters an angle in radians, unwrapping across the +/-pi boundary.
///
/// Without unwrapping, a head tilting through vertical produces an input
/// jump of nearly 2pi, and a naive filter sweeps the overlay all the way
/// around instead of nudging it.
public struct OneEuroAngleFilter: Sendable {
    private var inner: OneEuroFilter
    private var unwrapped: Double?
    private var lastInput: Double?

    public init(parameters: OneEuroParameters = .standard) {
        inner = OneEuroFilter(parameters: parameters)
    }

    public mutating func filter(_ radians: Double, timestamp: Double) -> Double {
        let continuous: Double
        if let lastInput, let unwrapped {
            var delta = radians - lastInput
            while delta > .pi { delta -= 2 * .pi }
            while delta < -.pi { delta += 2 * .pi }
            continuous = unwrapped + delta
        } else {
            continuous = radians
        }

        lastInput = radians
        unwrapped = continuous

        return Self.canonical(inner.filter(continuous, timestamp: timestamp))
    }

    public mutating func reset() {
        inner.reset()
        unwrapped = nil
        lastInput = nil
    }

    /// Wraps into [-pi, pi].
    static func canonical(_ radians: Double) -> Double {
        var r = radians
        while r > .pi { r -= 2 * .pi }
        while r < -.pi { r += 2 * .pi }
        return r
    }
}

/// Applies One-Euro smoothing to a whole `AnchorSet`, including
/// `faceScale`, which jitters just as much as the points do.
public struct AnchorSmoother: Sendable {
    private let parameters: OneEuroParameters
    private var pointFilters: [Anchor: OneEuroPointFilter] = [:]
    private var rollFilter: OneEuroAngleFilter
    private var scaleFilter: OneEuroFilter

    public init(parameters: OneEuroParameters = .standard) {
        self.parameters = parameters
        rollFilter = OneEuroAngleFilter(parameters: parameters)
        scaleFilter = OneEuroFilter(parameters: parameters)
    }

    public mutating func smooth(_ set: AnchorSet, timestamp: Double) -> AnchorSet {
        var smoothed: [Anchor: Vec2] = [:]
        for (anchor, point) in set.points {
            var filter = pointFilters[anchor] ?? OneEuroPointFilter(parameters: parameters)
            smoothed[anchor] = filter.filter(point, timestamp: timestamp)
            pointFilters[anchor] = filter
        }
        return AnchorSet(
            points: smoothed,
            headRoll: rollFilter.filter(set.headRoll, timestamp: timestamp),
            faceScale: scaleFilter.filter(set.faceScale, timestamp: timestamp)
        )
    }

    public mutating func reset() {
        pointFilters.removeAll()
        rollFilter.reset()
        scaleFilter.reset()
    }
}
