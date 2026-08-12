import Foundation

public struct PackLimits: Sendable, Equatable {
    public var maxLayers: Int
    public var maxTextureDimension: Int
    public var maxPackBytes: Int

    public init(maxLayers: Int = 8,
                maxTextureDimension: Int = 4096,
                maxPackBytes: Int = 16 * 1024 * 1024) {
        self.maxLayers = maxLayers
        self.maxTextureDimension = maxTextureDimension
        self.maxPackBytes = maxPackBytes
    }

    public static let standard = PackLimits()
}
