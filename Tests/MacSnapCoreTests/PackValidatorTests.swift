import Testing
import Foundation
@testable import MacSnapCore

private let pngMagic = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])

private func makePack(_ files: [String: Int]) throws -> URL {
    let dir = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("pack-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for (name, bytes) in files {
        let url = dir.appendingPathComponent(name)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if name.hasSuffix(".png") {
            var data = pngMagic
            if bytes > pngMagic.count {
                data.append(Data(repeating: 0, count: bytes - pngMagic.count))
            }
            try data.write(to: url)
        } else {
            try Data(repeating: 0, count: bytes).write(to: url)
        }
    }
    return dir
}

@Test func acceptsWellFormedPack() throws {
    let dir = try makePack(["ears.png": 1024])
    let m = FilterManifest(
        id: "dog", name: "Dog",
        layers: [LayerSpec(image: "ears.png", anchor: .faceTop, width: 1.4)])
    try PackValidator().validate(manifest: m, packDirectory: dir)
}

@Test func acceptsSameImageOnTwoLayers() throws {
    let dir = try makePack(["sparkle.png": 64])
    let m = FilterManifest(
        id: "x", name: "X",
        layers: [LayerSpec(image: "sparkle.png", anchor: .leftEye, width: 0.3),
                 LayerSpec(image: "sparkle.png", anchor: .rightEye, width: 0.3)])
    try PackValidator().validate(manifest: m, packDirectory: dir)
}

@Test func rejectsEmptyIdentifier() throws {
    let dir = try makePack([:])
    let m = FilterManifest(id: "   ", name: "X")
    #expect(throws: ManifestError.emptyIdentifier) {
        try PackValidator().validate(manifest: m, packDirectory: dir)
    }
}

@Test func rejectsParentTraversal() throws {
    let dir = try makePack([:])
    let m = FilterManifest(
        id: "evil", name: "Evil",
        layers: [LayerSpec(image: "../../secret.png", anchor: .faceTop, width: 1)])
    #expect(throws: ManifestError.assetEscapesPack("../../secret.png")) {
        try PackValidator().validate(manifest: m, packDirectory: dir)
    }
}

@Test func rejectsAbsolutePath() throws {
    let dir = try makePack([:])
    let m = FilterManifest(
        id: "evil", name: "Evil",
        layers: [LayerSpec(image: "/etc/passwd", anchor: .faceTop, width: 1)])
    #expect(throws: ManifestError.assetEscapesPack("/etc/passwd")) {
        try PackValidator().validate(manifest: m, packDirectory: dir)
    }
}

@Test func rejectsMissingAsset() throws {
    let dir = try makePack([:])
    let m = FilterManifest(
        id: "x", name: "X",
        layers: [LayerSpec(image: "absent.png", anchor: .faceTop, width: 1)])
    #expect(throws: ManifestError.assetMissing("absent.png")) {
        try PackValidator().validate(manifest: m, packDirectory: dir)
    }
}

@Test func rejectsTooManyLayers() throws {
    let dir = try makePack((0..<9).reduce(into: [:]) { $0["l\($1).png"] = 16 })
    let layers = (0..<9).map {
        LayerSpec(image: "l\($0).png", anchor: .faceTop, width: 1)
    }
    let m = FilterManifest(id: "x", name: "X", layers: layers)
    #expect(throws: ManifestError.tooManyLayers(found: 9, limit: 8)) {
        try PackValidator().validate(manifest: m, packDirectory: dir)
    }
}

@Test func rejectsNonPositiveWidth() throws {
    let dir = try makePack(["a.png": 16])
    let m = FilterManifest(
        id: "x", name: "X",
        layers: [LayerSpec(image: "a.png", anchor: .faceTop, width: 0)])
    #expect(throws: ManifestError.nonPositiveWidth(image: "a.png")) {
        try PackValidator().validate(manifest: m, packDirectory: dir)
    }
}

@Test func rejectsOversizePack() throws {
    let limits = PackLimits(maxLayers: 8, maxTextureDimension: 4096, maxPackBytes: 1024)
    let dir = try makePack(["a.png": 2048])
    let m = FilterManifest(
        id: "x", name: "X",
        layers: [LayerSpec(image: "a.png", anchor: .faceTop, width: 1)])
    #expect(throws: ManifestError.packTooLarge(bytes: 2048, limit: 1024)) {
        try PackValidator(limits: limits).validate(manifest: m, packDirectory: dir)
    }
}

@Test func rejectsUnreferencedOversizedFile() throws {
    let limits = PackLimits(maxLayers: 8, maxTextureDimension: 4096, maxPackBytes: 1024)
    let dir = try makePack(["a.png": 64, "junk.bin": 2048])
    let m = FilterManifest(
        id: "x", name: "X",
        layers: [LayerSpec(image: "a.png", anchor: .faceTop, width: 1)])
    #expect(throws: ManifestError.packTooLarge(bytes: 64 + 2048, limit: 1024)) {
        try PackValidator(limits: limits).validate(manifest: m, packDirectory: dir)
    }
}

@Test func rejectsNonPNGImage() throws {
    let dir = try makePack([:])
    try Data("not a png".utf8).write(to: dir.appendingPathComponent("a.png"))
    let m = FilterManifest(
        id: "x", name: "X",
        layers: [LayerSpec(image: "a.png", anchor: .faceTop, width: 1)])
    #expect(throws: ManifestError.notPNG("a.png")) {
        try PackValidator().validate(manifest: m, packDirectory: dir)
    }
}

@Test func rejectsSymlinkEscapingPack() throws {
    let dir = try makePack([:])
    let outside = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("outside-\(UUID().uuidString).png")
    try Data(repeating: 0, count: 16).write(to: outside)
    try FileManager.default.createSymbolicLink(
        at: dir.appendingPathComponent("link.png"), withDestinationURL: outside)
    let m = FilterManifest(
        id: "x", name: "X",
        layers: [LayerSpec(image: "link.png", anchor: .faceTop, width: 1)])
    #expect(throws: ManifestError.assetEscapesPack("link.png")) {
        try PackValidator().validate(manifest: m, packDirectory: dir)
    }
}
