import Foundation

public enum Anchor: String, Codable, Sendable, CaseIterable {
    case faceTop, faceCenter, leftEye, rightEye, noseTip, mouthCenter, chin
}

public enum RotationSource: String, Codable, Sendable {
    case headRoll
}

public struct LayerSpec: Codable, Equatable, Sendable {
    public var image: String
    public var anchor: Anchor
    /// Quad width in units of interocular distance. Height follows the
    /// image's aspect ratio, so authors never keep two numbers in sync.
    public var width: Double
    /// Where the anchor point sits within the image, normalized, with
    /// [0.5, 0.5] the centre. Dog ears want [0.5, 1.0] so the image's
    /// bottom edge pins to faceTop.
    public var origin: Vec2
    public var rotate: RotationSource?
    /// Applied after anchoring, in interocular units. When `rotate` is
    /// set, applied in the head's rotated frame.
    public var offset: Vec2?

    public init(image: String,
                anchor: Anchor,
                width: Double,
                origin: Vec2 = Vec2(x: 0.5, y: 0.5),
                rotate: RotationSource? = nil,
                offset: Vec2? = nil) {
        self.image = image
        self.anchor = anchor
        self.width = width
        self.origin = origin
        self.rotate = rotate
        self.offset = offset
    }

    private enum CodingKeys: String, CodingKey {
        case image, anchor, width, origin, rotate, offset
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.image = try c.decode(String.self, forKey: .image)
        self.anchor = try c.decode(Anchor.self, forKey: .anchor)
        self.width = try c.decode(Double.self, forKey: .width)
        self.origin = try c.decodeIfPresent(Vec2.self, forKey: .origin)
            ?? Vec2(x: 0.5, y: 0.5)
        self.rotate = try c.decodeIfPresent(RotationSource.self, forKey: .rotate)
        self.offset = try c.decodeIfPresent(Vec2.self, forKey: .offset)
    }
}

public struct FilterManifest: Codable, Equatable, Sendable {
    public static let supportedSchemaVersion = 1

    public var schemaVersion: Int
    public var id: String
    public var name: String
    public var layers: [LayerSpec]
    public var lut: String?

    public init(schemaVersion: Int = FilterManifest.supportedSchemaVersion,
                id: String,
                name: String,
                layers: [LayerSpec] = [],
                lut: String? = nil) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.name = name
        self.layers = layers
        self.lut = lut
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, name, layers, lut
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let version = try c.decode(Int.self, forKey: .schemaVersion)
        guard version == Self.supportedSchemaVersion else {
            throw ManifestError.unsupportedSchemaVersion(
                found: version,
                supported: Self.supportedSchemaVersion
            )
        }
        self.schemaVersion = version
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.layers = try c.decodeIfPresent([LayerSpec].self, forKey: .layers) ?? []
        self.lut = try c.decodeIfPresent(String.self, forKey: .lut)
    }

    /// Parses a manifest. Schema version is enforced in `init(from:)`.
    /// Structural validation that needs the surrounding directory lives in
    /// `PackValidator`.
    public static func decode(from data: Data) throws -> FilterManifest {
        do {
            return try JSONDecoder().decode(FilterManifest.self, from: data)
        } catch let error as ManifestError {
            throw error
        } catch {
            throw ManifestError.malformedJSON(String(describing: error))
        }
    }
}
