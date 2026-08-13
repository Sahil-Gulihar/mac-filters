import AppKit
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("Sources/MacSnapPreview/Filters")

func writePNG(width: Int, height: Int, to url: URL, body: (CGContext) -> Void) {
    try? FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ), let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
        fatalError("context failed for \(url.lastPathComponent)")
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    cg.clear(CGRect(x: 0, y: 0, width: width, height: height))
    cg.saveGState()
    cg.translateBy(x: 0, y: CGFloat(height))
    cg.scaleBy(x: 1, y: -1)
    cg.setShouldAntialias(true)
    body(cg)
    cg.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("png encode failed: \(url.lastPathComponent)")
    }
    try! data.write(to: url)
}

func fillEllipse(_ ctx: CGContext, _ rect: CGRect, r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat = 1) {
    ctx.setFillColor(CGColor(srgbRed: r, green: g, blue: b, alpha: a))
    ctx.fillEllipse(in: rect)
}

writePNG(width: 900, height: 320, to: root.appendingPathComponent("dog/ears.png")) { ctx in
    func ear(cx: CGFloat, flip: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: cx, y: 320)
        ctx.scaleBy(x: flip, y: 1)
        let outer = CGMutablePath()
        outer.move(to: CGPoint(x: -20, y: 0))
        outer.addCurve(to: CGPoint(x: 30, y: -280),
                       control1: CGPoint(x: -90, y: -40),
                       control2: CGPoint(x: -40, y: -240))
        outer.addCurve(to: CGPoint(x: 110, y: 0),
                       control1: CGPoint(x: 90, y: -250),
                       control2: CGPoint(x: 150, y: -30))
        outer.closeSubpath()
        ctx.setFillColor(CGColor(srgbRed: 0.45, green: 0.26, blue: 0.12, alpha: 1))
        ctx.addPath(outer)
        ctx.fillPath()
        ctx.setStrokeColor(CGColor(srgbRed: 0.22, green: 0.11, blue: 0.05, alpha: 1))
        ctx.setLineWidth(6)
        ctx.addPath(outer)
        ctx.strokePath()
        let inner = CGMutablePath()
        inner.move(to: CGPoint(x: 10, y: -20))
        inner.addCurve(to: CGPoint(x: 40, y: -200),
                       control1: CGPoint(x: -30, y: -50),
                       control2: CGPoint(x: 10, y: -170))
        inner.addCurve(to: CGPoint(x: 85, y: -20),
                       control1: CGPoint(x: 70, y: -180),
                       control2: CGPoint(x: 100, y: -40))
        inner.closeSubpath()
        ctx.setFillColor(CGColor(srgbRed: 0.93, green: 0.62, blue: 0.68, alpha: 1))
        ctx.addPath(inner)
        ctx.fillPath()
        ctx.restoreGState()
    }
    ear(cx: 230, flip: 1)
    ear(cx: 670, flip: -1)
}

writePNG(width: 280, height: 220, to: root.appendingPathComponent("dog/nose.png")) { ctx in
    fillEllipse(ctx, CGRect(x: 20, y: 30, width: 240, height: 170), r: 0.12, g: 0.08, b: 0.07)
    fillEllipse(ctx, CGRect(x: 70, y: 85, width: 50, height: 70), r: 0.05, g: 0.03, b: 0.03)
    fillEllipse(ctx, CGRect(x: 160, y: 85, width: 50, height: 70), r: 0.05, g: 0.03, b: 0.03)
    fillEllipse(ctx, CGRect(x: 55, y: 50, width: 70, height: 36), r: 1, g: 1, b: 1, a: 0.22)
}

writePNG(width: 820, height: 260, to: root.appendingPathComponent("shades/glasses.png")) { ctx in
    func lens(_ x: CGFloat) {
        fillEllipse(ctx, CGRect(x: x, y: 30, width: 300, height: 200), r: 0.05, g: 0.05, b: 0.06)
        fillEllipse(ctx, CGRect(x: x + 18, y: 48, width: 264, height: 164), r: 0.08, g: 0.10, b: 0.16, a: 0.90)
        fillEllipse(ctx, CGRect(x: x + 50, y: 58, width: 90, height: 36), r: 1, g: 1, b: 1, a: 0.18)
    }
    lens(30)
    lens(490)
    ctx.setFillColor(CGColor(srgbRed: 0.05, green: 0.05, blue: 0.06, alpha: 1))
    ctx.fill(CGRect(x: 310, y: 110, width: 200, height: 28))
}

let warm = root.appendingPathComponent("warm/warm.cube")
try? FileManager.default.createDirectory(
    at: warm.deletingLastPathComponent(), withIntermediateDirectories: true)
var cube = """
TITLE "Warm"
LUT_3D_SIZE 17
DOMAIN_MIN 0.0 0.0 0.0
DOMAIN_MAX 1.0 1.0 1.0

"""
let n = 17
for b in 0..<n {
    for g in 0..<n {
        for r in 0..<n {
            let rf = Float(r) / Float(n - 1)
            let gf = Float(g) / Float(n - 1)
            let bf = Float(b) / Float(n - 1)
            cube += String(format: "%.6f %.6f %.6f\n",
                           min(1, rf * 1.12 + 0.04),
                           min(1, gf * 1.02),
                           max(0, bf * 0.82))
        }
    }
}
try! cube.write(to: warm, atomically: true, encoding: .utf8)
print("wrote preview filters to \(root.path)")
