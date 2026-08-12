import Foundation

/// The runtime configuration the app publishes and the capture queue
/// reads once per frame.
///
/// This is a value type on purpose. The property callback and the capture
/// delegate run on different queues; publishing an immutable snapshot
/// atomically means the capture queue never blocks and never sees a torn
/// read.
///
/// Persisted as `state.json` in the App Group so the extension can restore
/// the user's last filter at startup without the app running.
public struct FilterConfig: Codable, Equatable, Sendable {
    public let filterID: String?
    /// 0...1. Mixes the LUT back toward the source and scales overlay
    /// alpha. At 0 the output is pixel-identical to bypass.
    public let intensity: Double
    public let bypass: Bool
    public let sourceCameraID: String?

    public init(filterID: String?,
                intensity: Double,
                bypass: Bool,
                sourceCameraID: String?) {
        self.filterID = filterID
        self.intensity = min(1.0, max(0.0, intensity))
        self.bypass = bypass
        self.sourceCameraID = sourceCameraID
    }

    public static let bypassed = FilterConfig(
        filterID: nil, intensity: 1.0, bypass: true, sourceCameraID: nil)

    /// True when no work needs doing, so the pipeline can forward the
    /// source buffer untouched.
    public var isEffectivelyBypassed: Bool {
        bypass || filterID == nil || intensity == 0
    }

    private enum CodingKeys: String, CodingKey {
        case filterID, intensity, bypass, sourceCameraID
    }

    /// Decoding clamps and defaults rather than throwing. A hand-edited or
    /// truncated `state.json` must degrade to bypass, not stop the
    /// extension from starting.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.filterID = try c.decodeIfPresent(String.self, forKey: .filterID)
        let raw = try c.decodeIfPresent(Double.self, forKey: .intensity) ?? 1.0
        self.intensity = min(1.0, max(0.0, raw))
        self.bypass = try c.decodeIfPresent(Bool.self, forKey: .bypass) ?? false
        self.sourceCameraID = try c.decodeIfPresent(String.self, forKey: .sourceCameraID)
    }
}
