import Testing
import Foundation
import simd
@testable import MacSnapCore

private func fixture(_ name: String) throws -> String {
    let url = try #require(Bundle.module.url(
        forResource: name, withExtension: nil, subdirectory: "Fixtures"))
    return try String(contentsOf: url, encoding: .utf8)
}

@Test func parsesIdentityFixture() throws {
    let lut = try CubeLUT.parse(fixture("identity17.cube"))
    #expect(lut.size == 17)
    #expect(lut.title == "Identity 17")
    #expect(lut.entries.count == 17 * 17 * 17)
    #expect(lut.domainMin == SIMD3<Float>(0, 0, 0))
    #expect(lut.domainMax == SIMD3<Float>(1, 1, 1))
}

@Test func redVariesFastest() throws {
    let lut = try CubeLUT.parse(fixture("identity17.cube"))
    // Second entry differs from the first in red only.
    let d = lut.entries[1] - lut.entries[0]
    #expect(d.x > 0)
    #expect(d.y == 0)
    #expect(d.z == 0)
}

@Test func identityLUTSamplesToInput() throws {
    let lut = try CubeLUT.identity(size: 17)
    let input = SIMD3<Float>(0.3, 0.6, 0.9)
    let out = lut.sample(input)
    #expect(abs(out.x - input.x) < 1e-4)
    #expect(abs(out.y - input.y) < 1e-4)
    #expect(abs(out.z - input.z) < 1e-4)
}

@Test func skipsCommentsAndBlankLines() throws {
    let text = """
    # a comment

    LUT_3D_SIZE 17
    \(identityBody(17))
    """
    let lut = try CubeLUT.parse(text)
    #expect(lut.size == 17)
}

@Test func parsesCRLFIdentityHeader() throws {
    let text = "TITLE \"Identity 17\"\r\nLUT_3D_SIZE 17\r\nDOMAIN_MIN 0.0 0.0 0.0\r\nDOMAIN_MAX 1.0 1.0 1.0\r\n"
        + identityBody(17).replacingOccurrences(of: "\n", with: "\r\n")
    let lut = try CubeLUT.parse(text)
    #expect(lut.size == 17)
    #expect(lut.title == "Identity 17")
    #expect(lut.entries.count == 17 * 17 * 17)
}

@Test func parsesTabSeparatedSize() throws {
    let text = "LUT_3D_SIZE\t17\n" + identityBody(17)
    let lut = try CubeLUT.parse(text)
    #expect(lut.size == 17)
}

@Test func acceptsTrailingHashCommentOnEntry() throws {
    var lines = ["LUT_3D_SIZE 17"]
    for b in 0..<17 {
        for g in 0..<17 {
            for r in 0..<17 {
                let d = Float(17 - 1)
                let rgb = "\(Float(r) / d) \(Float(g) / d) \(Float(b) / d)"
                lines.append(r == 0 && g == 0 && b == 0 ? "\(rgb) # comment" : rgb)
            }
        }
    }
    let lut = try CubeLUT.parse(lines.joined(separator: "\n"))
    #expect(lut.entries.count == 17 * 17 * 17)
    #expect(lut.entries[0] == SIMD3<Float>(0, 0, 0))
}

@Test func rejectsUnsupportedLatticeSize() {
    let text = "LUT_3D_SIZE 8\n" + identityBody(8)
    #expect(throws: ManifestError.unsupportedLatticeSize(8)) {
        _ = try CubeLUT.parse(text)
    }
}

@Test func rejectsWrongEntryCount() {
    let text = "LUT_3D_SIZE 17\n0.0 0.0 0.0\n"
    #expect(throws: ManifestError.self) {
        _ = try CubeLUT.parse(text)
    }
}

@Test func rejectsMissingSizeDeclaration() {
    #expect(throws: ManifestError.self) {
        _ = try CubeLUT.parse("0.0 0.0 0.0\n")
    }
}

@Test func honoursDomainBounds() throws {
    let text = """
    LUT_3D_SIZE 17
    DOMAIN_MIN 0.0 0.0 0.0
    DOMAIN_MAX 0.5 0.5 0.5
    \(identityBody(17))
    """
    let lut = try CubeLUT.parse(text)
    #expect(lut.domainMax == SIMD3<Float>(0.5, 0.5, 0.5))
    // Input at the top of the domain maps to the last lattice entry.
    let out = lut.sample(SIMD3<Float>(0.5, 0.5, 0.5))
    #expect(abs(out.x - 1.0) < 1e-4)
}

@Test func validatorAcceptsPackWithValidCube() throws {
    let dir = try makeCubePack()
    let m = FilterManifest(id: "vintage", name: "Vintage", lut: "grade.cube")
    try PackValidator().validate(manifest: m, packDirectory: dir)
}

@Test func validatorRejectsMalformedCube() throws {
    let dir = try makeCubePack()
    try Data("not a cube".utf8).write(to: dir.appendingPathComponent("grade.cube"))
    let m = FilterManifest(id: "vintage", name: "Vintage", lut: "grade.cube")
    #expect(throws: ManifestError.self) {
        try PackValidator().validate(manifest: m, packDirectory: dir)
    }
}

private func makeCubePack() throws -> URL {
    let dir = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("cube-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try fixture("identity17.cube")
        .write(to: dir.appendingPathComponent("grade.cube"), atomically: true, encoding: .utf8)
    return dir
}

private func identityBody(_ n: Int) -> String {
    var lines: [String] = []
    for b in 0..<n {
        for g in 0..<n {
            for r in 0..<n {
                let d = Float(n - 1)
                lines.append("\(Float(r) / d) \(Float(g) / d) \(Float(b) / d)")
            }
        }
    }
    return lines.joined(separator: "\n")
}
