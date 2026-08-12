import Foundation

/// A 2D point or vector. Encodes as a two-element JSON array so filter
/// manifests can write `[0.5, 1.0]` rather than `{"x": 0.5, "y": 1.0}`.
public struct Vec2: Equatable, Sendable, Codable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        guard container.count == 2 else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath,
                      debugDescription: "Vec2 requires exactly 2 elements")
            )
        }
        self.x = try container.decode(Double.self)
        self.y = try container.decode(Double.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(x)
        try container.encode(y)
    }

    public static let zero = Vec2(x: 0, y: 0)

    public var length: Double { (x * x + y * y).squareRoot() }

    /// Angle in radians, measured counter-clockwise from the +x axis.
    public var angle: Double { atan2(y, x) }

    public func distance(to other: Vec2) -> Double { (other - self).length }

    public static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(x: a.x + b.x, y: a.y + b.y) }
    public static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(x: a.x - b.x, y: a.y - b.y) }
    public static func * (a: Vec2, s: Double) -> Vec2 { Vec2(x: a.x * s, y: a.y * s) }
}
