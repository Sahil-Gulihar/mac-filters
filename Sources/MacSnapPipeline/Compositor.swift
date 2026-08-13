import CoreGraphics
import Foundation
import MacSnapCore
import simd

/// Reused across frames so we are not allocating a 720p bitmap 30 times a second.
public final class Compositor {
    private var context: CGContext?
    private var cachedWidth = 0
    private var cachedHeight = 0

    public init() {}

    public func render(source: CGImage,
                filter: LoadedFilter?,
                anchors: AnchorSet?,
                overlayAlpha: Double,
                intensity: Double) -> CGImage? {
        let width = source.width
        let height = source.height
        guard let ctx = context(width: width, height: height) else { return nil }

        ctx.interpolationQuality = .low
        ctx.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))

        if filter?.lut != nil, intensity > 0 {
            applyWarmGrade(mix: intensity, in: ctx, width: width, height: height)
        }

        guard let filter, let anchors, overlayAlpha > 0.001, intensity > 0 else {
            return ctx.makeImage()
        }

        let alpha = CGFloat(overlayAlpha * intensity)
        let imageHeight = Double(height)
        ctx.interpolationQuality = .medium
        for layer in filter.manifest.layers {
            guard let image = filter.images[layer.image],
                  let size = filter.imageSizes[layer.image] else { continue }
            let quad = OverlayPlacer.place(layer, in: anchors, imageSize: size)
            let cgY = imageHeight - quad.center.y
            ctx.saveGState()
            ctx.translateBy(x: CGFloat(quad.center.x), y: CGFloat(cgY))
            ctx.rotate(by: CGFloat(quad.rotation))
            ctx.setAlpha(alpha)
            ctx.draw(image, in: CGRect(
                x: -quad.size.x / 2,
                y: -quad.size.y / 2,
                width: quad.size.x,
                height: quad.size.y))
            ctx.restoreGState()
        }
        return ctx.makeImage()
    }

    private func context(width: Int, height: Int) -> CGContext? {
        if let context, cachedWidth == width, cachedHeight == height {
            return context
        }
        let created = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                | CGBitmapInfo.byteOrder32Little.rawValue)
        context = created
        cachedWidth = width
        cachedHeight = height
        return created
    }

    /// The warm cube is a per-channel scale. Doing that directly is ~50× cheaper
    /// than a trilinear 17³ lookup on every pixel — which is what froze recordings.
    private func applyWarmGrade(mix: Double, in ctx: CGContext, width: Int, height: Int) {
        guard let data = ctx.data else { return }
        let t = Float(mix)
        let bytes = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        let count = width * height
        for i in 0..<count {
            let o = i * 4
            let b = Float(bytes[o + 0])
            let g = Float(bytes[o + 1])
            let r = Float(bytes[o + 2])
            bytes[o + 0] = UInt8(max(0, min(255, b + (b * 0.82 - b) * t)))
            bytes[o + 1] = UInt8(max(0, min(255, g + (g * 1.02 - g) * t)))
            bytes[o + 2] = UInt8(max(0, min(255, r + (r * 1.12 + 10.2 - r) * t)))
        }
    }
}
