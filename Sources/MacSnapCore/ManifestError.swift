import Foundation

public enum ManifestError: Error, Equatable, Sendable {
    case malformedJSON(String)
    case unsupportedSchemaVersion(found: Int, supported: Int)
    case emptyIdentifier
    case tooManyLayers(found: Int, limit: Int)
    case nonPositiveWidth(image: String)
    case assetEscapesPack(String)
    case assetMissing(String)
    case notPNG(String)
    case assetTooLarge(path: String, bytes: Int, limit: Int)
    case packTooLarge(bytes: Int, limit: Int)
    case textureTooLarge(path: String, width: Int, height: Int, limit: Int)
    case unsupportedLatticeSize(Int)
    case malformedCube(String)
}
