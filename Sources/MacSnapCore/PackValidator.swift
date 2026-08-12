import Foundation

/// Enforces the structural rules a filter pack must satisfy before it is
/// loaded. Runs in the app before copying a pack into the App Group, and
/// again in the extension before loading — the extension does not trust
/// the app.
public struct PackValidator: Sendable {
    private let limits: PackLimits

    public init(limits: PackLimits = .standard) {
        self.limits = limits
    }

    public func validate(manifest: FilterManifest, packDirectory: URL) throws {
        guard !manifest.id.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw ManifestError.emptyIdentifier
        }
        guard manifest.layers.count <= limits.maxLayers else {
            throw ManifestError.tooManyLayers(
                found: manifest.layers.count, limit: limits.maxLayers)
        }

        for layer in manifest.layers {
            guard layer.width > 0 else {
                throw ManifestError.nonPositiveWidth(image: layer.image)
            }
        }

        var assets = manifest.layers.map(\.image)
        if let lut = manifest.lut { assets.append(lut) }

        var total = 0
        var counted = Set<String>()
        for asset in assets {
            let url = try resolve(asset, in: packDirectory)
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw ManifestError.assetMissing(asset)
            }
            if counted.insert(asset).inserted {
                let size = try FileManager.default
                    .attributesOfItem(atPath: url.path)[.size] as? Int ?? 0
                total += size
            }
        }

        for layer in manifest.layers {
            let url = try resolve(layer.image, in: packDirectory)
            guard Self.isPNG(url) else {
                throw ManifestError.notPNG(layer.image)
            }
        }

        if let lut = manifest.lut {
            let url = try resolve(lut, in: packDirectory)
            _ = try CubeLUT.parseFile(at: url)
        }

        guard total <= limits.maxPackBytes else {
            throw ManifestError.packTooLarge(bytes: total, limit: limits.maxPackBytes)
        }
    }

    /// Resolves an asset path and proves it stays inside the pack.
    /// `resolvingSymlinksInPath` is what catches a symlink pointing out.
    private func resolve(_ relativePath: String, in packDirectory: URL) throws -> URL {
        guard !relativePath.hasPrefix("/") else {
            throw ManifestError.assetEscapesPack(relativePath)
        }
        let root = packDirectory.standardizedFileURL.resolvingSymlinksInPath()
        let candidate = packDirectory.appendingPathComponent(relativePath)
            .standardizedFileURL.resolvingSymlinksInPath()

        let rootComponents = root.pathComponents
        let candidateComponents = candidate.pathComponents
        guard candidateComponents.count > rootComponents.count,
              Array(candidateComponents.prefix(rootComponents.count)) == rootComponents
        else {
            throw ManifestError.assetEscapesPack(relativePath)
        }
        return candidate
    }

    private static let pngMagic = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])

    private static func isPNG(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let prefix = try? handle.read(upToCount: pngMagic.count)
        return prefix == pngMagic
    }
}
