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

        for asset in assets {
            let url = try resolve(asset, in: packDirectory)
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw ManifestError.assetMissing(asset)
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

        // Count every regular file under the pack directory (referenced or
        // not), each resolved path once. Escaping symlinks are skipped.
        let total = try packByteSize(of: packDirectory)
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

        guard staysInsidePack(candidate, root: root) else {
            throw ManifestError.assetEscapesPack(relativePath)
        }
        return candidate
    }

    /// Sum of regular-file sizes under `packDirectory`. Paths that escape
    /// the pack after symlink resolution are skipped; each resolved path
    /// is counted at most once.
    private func packByteSize(of packDirectory: URL) throws -> Int {
        let root = packDirectory.standardizedFileURL.resolvingSymlinksInPath()
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsPackageDescendants]
        ) else {
            return 0
        }

        var total = 0
        var counted = Set<String>()
        while let item = enumerator.nextObject() as? URL {
            let resolved = item.standardizedFileURL.resolvingSymlinksInPath()
            guard staysInsidePack(resolved, root: root) else { continue }
            guard counted.insert(resolved.path).inserted else { continue }

            do {
                let values = try resolved.resourceValues(
                    forKeys: [.isRegularFileKey, .fileSizeKey])
                guard values.isRegularFile == true else { continue }
                if let size = values.fileSize {
                    total += size
                } else {
                    let attrs = try FileManager.default
                        .attributesOfItem(atPath: resolved.path)
                    total += attrs[.size] as? Int ?? 0
                }
            } catch let error as ManifestError {
                throw error
            } catch {
                throw ManifestError.assetMissing(
                    resolved.path.replacingOccurrences(
                        of: root.path + "/", with: ""))
            }
        }
        return total
    }

    private func staysInsidePack(_ candidate: URL, root: URL) -> Bool {
        let rootComponents = root.pathComponents
        let candidateComponents = candidate.pathComponents
        return candidateComponents.count > rootComponents.count
            && Array(candidateComponents.prefix(rootComponents.count)) == rootComponents
    }

    private static let pngMagic = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])

    private static func isPNG(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let prefix = try? handle.read(upToCount: pngMagic.count)
        return prefix == pngMagic
    }
}
