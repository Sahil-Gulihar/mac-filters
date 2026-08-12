import Testing
import Foundation
@testable import MacSnapCore

private let dogManifest = """
{
  "schemaVersion": 1,
  "id": "dog",
  "name": "Dog",
  "layers": [
    { "image": "ears.png", "anchor": "faceTop", "width": 1.4,
      "origin": [0.5, 1.0], "rotate": "headRoll" },
    { "image": "nose.png", "anchor": "noseTip", "width": 0.35 }
  ],
  "lut": "warm.cube"
}
"""

@Test func decodesFullManifest() throws {
    let m = try FilterManifest.decode(from: Data(dogManifest.utf8))
    #expect(m.id == "dog")
    #expect(m.name == "Dog")
    #expect(m.lut == "warm.cube")
    #expect(m.layers.count == 2)
    #expect(m.layers[0].anchor == .faceTop)
    #expect(m.layers[0].width == 1.4)
    #expect(m.layers[0].origin == Vec2(x: 0.5, y: 1.0))
    #expect(m.layers[0].rotate == .headRoll)
    #expect(m.layers[1].rotate == nil)
}

@Test func originDefaultsToCentre() throws {
    let m = try FilterManifest.decode(from: Data(dogManifest.utf8))
    #expect(m.layers[1].origin == Vec2(x: 0.5, y: 0.5))
}

@Test func decodesLUTOnlyFilterWithNoLayers() throws {
    let json = """
    { "schemaVersion": 1, "id": "vintage", "name": "Vintage", "lut": "vintage.cube" }
    """
    let m = try FilterManifest.decode(from: Data(json.utf8))
    #expect(m.layers.isEmpty)
    #expect(m.lut == "vintage.cube")
}

@Test func rejectsUnknownSchemaVersion() {
    let json = """
    { "schemaVersion": 2, "id": "x", "name": "X" }
    """
    #expect(throws: ManifestError.unsupportedSchemaVersion(found: 2, supported: 1)) {
        _ = try FilterManifest.decode(from: Data(json.utf8))
    }
}

@Test func jsonDecoderRejectsUnknownSchemaVersion() {
    let json = """
    { "schemaVersion": 2, "id": "x", "name": "X" }
    """
    #expect(throws: ManifestError.unsupportedSchemaVersion(found: 2, supported: 1)) {
        _ = try JSONDecoder().decode(FilterManifest.self, from: Data(json.utf8))
    }
}

@Test func rejectsMissingSchemaVersion() {
    let json = """
    { "id": "x", "name": "X" }
    """
    #expect(throws: ManifestError.self) {
        _ = try FilterManifest.decode(from: Data(json.utf8))
    }
}

@Test func rejectsUnknownAnchor() {
    let json = """
    { "schemaVersion": 1, "id": "x", "name": "X",
      "layers": [{ "image": "a.png", "anchor": "elbow", "width": 1.0 }] }
    """
    #expect(throws: ManifestError.self) {
        _ = try FilterManifest.decode(from: Data(json.utf8))
    }
}

@Test func rejectsMalformedJSON() {
    #expect(throws: ManifestError.self) {
        _ = try FilterManifest.decode(from: Data("{ not json".utf8))
    }
}
