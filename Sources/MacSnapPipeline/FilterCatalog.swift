import AppKit
import Foundation
import MacSnapCore

public struct LoadedFilter {
    public var manifest: FilterManifest
    public var images: [String: CGImage]
    public var imageSizes: [String: ImageSize]
    public var lut: CubeLUT?
}

public enum FilterCatalog {
    public static func load() throws -> [LoadedFilter] {
        let root = try packRoot()
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
            .sorted()
            .filter { !$0.hasPrefix(".") }
        return try names.compactMap { name in
            let dir = root.appendingPathComponent(name)
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: dir.path, isDirectory: &isDir),
                  isDir.boolValue else { return nil }
            return try loadPack(at: dir)
        }
    }

    private static func packRoot() throws -> URL {
        if let appResources = Bundle.main.resourceURL?
            .appendingPathComponent("Filters"),
           FileManager.default.fileExists(atPath: appResources.path) {
            return appResources
        }
        if let bundled = Bundle.module.resourceURL?
            .appendingPathComponent("Filters"),
           FileManager.default.fileExists(atPath: bundled.path) {
            return bundled
        }
        // Running the raw binary from swift build: look next to the exe, then repo.
        let exe = URL(fileURLWithPath: CommandLine.arguments[0])
            .deletingLastPathComponent()
        let siblings = [
            exe.appendingPathComponent("Filters"),
            exe.appendingPathComponent("MacSnapCore_MacSnapPreview.bundle/Contents/Resources/Filters"),
            exe.appendingPathComponent("MacSnapCore_MacSnapPipeline.bundle/Contents/Resources/Filters"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("Sources/MacSnapPipeline/Filters"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("Sources/MacSnapPreview/Filters")
        ]
        if let hit = siblings.first(where: {
            FileManager.default.fileExists(atPath: $0.path)
        }) {
            return hit
        }
        throw PreviewError.noFilterPacks
    }

    private static func loadPack(at dir: URL) throws -> LoadedFilter {
        let data = try Data(contentsOf: dir.appendingPathComponent("manifest.json"))
        let manifest = try FilterManifest.decode(from: data)
        try PackValidator().validate(manifest: manifest, packDirectory: dir)

        var images: [String: CGImage] = [:]
        var sizes: [String: ImageSize] = [:]
        for layer in manifest.layers {
            let url = dir.appendingPathComponent(layer.image)
            guard let image = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                throw PreviewError.missingImage(layer.image)
            }
            images[layer.image] = image
            sizes[layer.image] = ImageSize(width: image.width, height: image.height)
        }
        var lut: CubeLUT?
        if let name = manifest.lut {
            lut = try CubeLUT.parseFile(at: dir.appendingPathComponent(name))
        }
        return LoadedFilter(manifest: manifest, images: images, imageSizes: sizes, lut: lut)
    }
}

public enum PreviewError: Error, CustomStringConvertible {
    case noFilterPacks
    case noCamera
    case missingImage(String)

    public var description: String {
        switch self {
        case .noFilterPacks: "No filter packs found"
        case .noCamera: "No camera available"
        case .missingImage(let name): "Missing image \(name)"
        }
    }
}
