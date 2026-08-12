import Testing
import Foundation
@testable import MacSnapCore

private func anchors(roll: Double = 0, scale: Double = 200) -> AnchorSet {
    AnchorSet(
        points: [
            .faceTop: Vec2(x: 500, y: 280),
            .noseTip: Vec2(x: 500, y: 500)
        ],
        headRoll: roll,
        faceScale: scale)
}

@Test func centredOriginSitsOnTheAnchor() {
    let layer = LayerSpec(image: "n.png", anchor: .noseTip, width: 0.5)
    let quad = OverlayPlacer.place(layer, in: anchors(), imageSize: ImageSize(width: 100, height: 100))
    #expect(quad.center == Vec2(x: 500, y: 500))
    #expect(quad.size.x == 100)
    #expect(quad.size.y == 100)
    #expect(quad.rotation == 0)
}

@Test func widthScalesByInterocularDistance() {
    let layer = LayerSpec(image: "n.png", anchor: .noseTip, width: 1.4)
    let quad = OverlayPlacer.place(layer, in: anchors(scale: 200), imageSize: ImageSize(width: 200, height: 100))
    #expect(quad.size.x == 280)
    #expect(quad.size.y == 140)
}

@Test func bottomOriginPinsImageBottomToAnchor() {
    // Dog ears: origin [0.5, 1.0] means the bottom-centre of the image
    // sits on faceTop, so the quad centre is half a height above it.
    let layer = LayerSpec(
        image: "ears.png", anchor: .faceTop, width: 1.4,
        origin: Vec2(x: 0.5, y: 1.0), rotate: .headRoll)
    let quad = OverlayPlacer.place(layer, in: anchors(), imageSize: ImageSize(width: 280, height: 140))
    #expect(quad.size.x == 280)
    #expect(quad.size.y == 140)
    #expect(abs(quad.center.x - 500) < 1e-9)
    #expect(abs(quad.center.y - 210) < 1e-9)
}

@Test func unrotatedOffsetIsInImageAxes() {
    let layer = LayerSpec(
        image: "n.png", anchor: .noseTip, width: 0.5,
        offset: Vec2(x: 0.25, y: 0))
    let quad = OverlayPlacer.place(layer, in: anchors(), imageSize: ImageSize(width: 100, height: 100))
    #expect(abs(quad.center.x - 550) < 1e-9)
    #expect(abs(quad.center.y - 500) < 1e-9)
}

@Test func rotatedOffsetMovesInTheHeadFrame() {
    // 90° CCW in y-down: local +x (right) becomes screen -y (up).
    let layer = LayerSpec(
        image: "n.png", anchor: .noseTip, width: 0.5,
        rotate: .headRoll,
        offset: Vec2(x: 0.25, y: 0))
    let quad = OverlayPlacer.place(
        layer, in: anchors(roll: .pi / 2), imageSize: ImageSize(width: 100, height: 100))
    #expect(abs(quad.center.x - 500) < 1e-9)
    #expect(abs(quad.center.y - 450) < 1e-9)
    #expect(abs(quad.rotation - .pi / 2) < 1e-9)
}

@Test func screenAlignedLayerIgnoresHeadRollForOffsetAndRotation() {
    let layer = LayerSpec(
        image: "n.png", anchor: .noseTip, width: 0.5,
        offset: Vec2(x: 0.25, y: 0))
    let quad = OverlayPlacer.place(
        layer, in: anchors(roll: .pi / 2), imageSize: ImageSize(width: 100, height: 100))
    #expect(abs(quad.center.x - 550) < 1e-9)
    #expect(abs(quad.center.y - 500) < 1e-9)
    #expect(quad.rotation == 0)
}
