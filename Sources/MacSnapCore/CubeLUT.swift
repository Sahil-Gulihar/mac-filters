import Foundation
import simd

/// A 3D lookup table parsed from an Adobe Cube LUT file.
///
/// Entries are stored with **red varying fastest**, matching the Cube
/// specification, so `entries[r + size * (g + size * b)]`.
///
/// The LUT is applied in gamma-encoded sRGB, not linear light. This is how
/// `.cube` files are authored in video tools, and changing it silently
/// breaks every filter's appearance.
public struct CubeLUT: Sendable, Equatable {
    public static let supportedSizes: Set<Int> = [17, 25, 32, 33]

    public let size: Int
    public let domainMin: SIMD3<Float>
    public let domainMax: SIMD3<Float>
    public let entries: [SIMD3<Float>]
    public let title: String?

    public init(size: Int,
                domainMin: SIMD3<Float>,
                domainMax: SIMD3<Float>,
                entries: [SIMD3<Float>],
                title: String? = nil) {
        self.size = size
        self.domainMin = domainMin
        self.domainMax = domainMax
        self.entries = entries
        self.title = title
    }

    public static func parse(_ text: String) throws -> CubeLUT {
        var size: Int?
        var domainMin = SIMD3<Float>(0, 0, 0)
        var domainMax = SIMD3<Float>(1, 1, 1)
        var title: String?
        var entries: [SIMD3<Float>] = []

        // Split on any newline Character (LF, CR, or CRLF grapheme) so
        // Windows-authored .cube files are not treated as one long line.
        for rawLine in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            var line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if let hash = line.firstIndex(of: "#") {
                line = String(line[..<hash])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if line.isEmpty { continue }

            let parts = line.split(whereSeparator: \.isWhitespace)
            guard let keyword = parts.first else { continue }

            switch keyword {
            case "TITLE":
                title = line.dropFirst("TITLE".count)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            case "LUT_3D_SIZE":
                guard parts.count == 2, let n = Int(parts[1]) else {
                    throw ManifestError.malformedCube("bad LUT_3D_SIZE: \(line)")
                }
                guard supportedSizes.contains(n) else {
                    throw ManifestError.unsupportedLatticeSize(n)
                }
                size = n
                entries.reserveCapacity(n * n * n)
            case "DOMAIN_MIN", "DOMAIN_MAX":
                guard parts.count == 4,
                      let r = Float(parts[1]),
                      let g = Float(parts[2]),
                      let b = Float(parts[3]) else {
                    throw ManifestError.malformedCube("bad domain: \(line)")
                }
                if keyword == "DOMAIN_MIN" {
                    domainMin = SIMD3(r, g, b)
                } else {
                    domainMax = SIMD3(r, g, b)
                }
            case "LUT_1D_SIZE":
                throw ManifestError.malformedCube("1D LUTs are not supported")
            default:
                guard parts.count == 3,
                      let r = Float(parts[0]),
                      let g = Float(parts[1]),
                      let b = Float(parts[2]) else {
                    throw ManifestError.malformedCube("bad entry: \(line)")
                }
                entries.append(SIMD3(r, g, b))
            }
        }

        guard let n = size else {
            throw ManifestError.malformedCube("missing LUT_3D_SIZE")
        }
        guard entries.count == n * n * n else {
            throw ManifestError.malformedCube(
                "expected \(n * n * n) entries, found \(entries.count)")
        }
        guard all(domainMax .> domainMin) else {
            throw ManifestError.malformedCube("DOMAIN_MAX must exceed DOMAIN_MIN")
        }

        return CubeLUT(size: n, domainMin: domainMin, domainMax: domainMax,
                       entries: entries, title: title)
    }

    /// Called from `PackValidator` once this type exists. Not used on the
    /// hot path.
    public static func parseFile(at url: URL) throws -> CubeLUT {
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw ManifestError.malformedCube(String(describing: error))
        }
        return try parse(text)
    }

    public static func identity(size n: Int) throws -> CubeLUT {
        guard supportedSizes.contains(n) else {
            throw ManifestError.unsupportedLatticeSize(n)
        }
        var entries: [SIMD3<Float>] = []
        entries.reserveCapacity(n * n * n)
        let d = Float(n - 1)
        for b in 0..<n {
            for g in 0..<n {
                for r in 0..<n {
                    entries.append(SIMD3(Float(r) / d, Float(g) / d, Float(b) / d))
                }
            }
        }
        return CubeLUT(size: n,
                       domainMin: SIMD3(0, 0, 0),
                       domainMax: SIMD3(1, 1, 1),
                       entries: entries,
                       title: "Identity \(n)")
    }

    /// Trilinear sample. Used to cross-check the Metal implementation in
    /// Plan 2's golden-image tests, not on the hot path.
    public func sample(_ rgb: SIMD3<Float>) -> SIMD3<Float> {
        let normalized = (rgb - domainMin) / (domainMax - domainMin)
        let clamped = simd_clamp(normalized, SIMD3(repeating: 0), SIMD3(repeating: 1))
        let coordinate = clamped * Float(size - 1)

        let base = SIMD3<Int>(Int(coordinate.x.rounded(.down)),
                              Int(coordinate.y.rounded(.down)),
                              Int(coordinate.z.rounded(.down)))
        let next = SIMD3<Int>(min(base.x + 1, size - 1),
                              min(base.y + 1, size - 1),
                              min(base.z + 1, size - 1))
        let frac = coordinate - SIMD3<Float>(Float(base.x), Float(base.y), Float(base.z))

        func at(_ r: Int, _ g: Int, _ b: Int) -> SIMD3<Float> {
            entries[r + size * (g + size * b)]
        }

        let c00 = mix(at(base.x, base.y, base.z), at(next.x, base.y, base.z), t: frac.x)
        let c01 = mix(at(base.x, base.y, next.z), at(next.x, base.y, next.z), t: frac.x)
        let c10 = mix(at(base.x, next.y, base.z), at(next.x, next.y, base.z), t: frac.x)
        let c11 = mix(at(base.x, next.y, next.z), at(next.x, next.y, next.z), t: frac.x)

        let c0 = mix(c00, c10, t: frac.y)
        let c1 = mix(c01, c11, t: frac.y)
        return mix(c0, c1, t: frac.z)
    }

    private func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, t: Float) -> SIMD3<Float> {
        a + (b - a) * t
    }
}
