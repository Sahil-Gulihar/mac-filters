import CoreGraphics
import CoreMedia
import Foundation
import MacSnapCore
import VideoToolbox
import Vision

public final class FrameProcessor: @unchecked Sendable {
    private let filters: [LoadedFilter]
    private let lock = NSLock()
    private var config: FilterConfig
    private let vision = VNSequenceRequestHandler()
    private let solver = AnchorSolver()
    private var smoother = AnchorSmoother()
    private var visibility = FaceVisibility()
    private var previousFace: MacSnapCore.FaceObservation?
    private var lastObservation: MacSnapCore.FaceObservation?
    private var lastAnchors: AnchorSet?
    private var frameIndex = 0
    private let compositor = Compositor()

    public init(filters: [LoadedFilter], config: FilterConfig = FilterStore.load()) {
        self.filters = filters
        self.config = config
    }

    public func apply(_ config: FilterConfig) {
        lock.lock()
        self.config = config
        lock.unlock()
    }

    public func process(pixelBuffer: CVPixelBuffer, timestamp: Double) -> CGImage? {
        var cgImage: CGImage?
        VTCreateCGImageFromCVPixelBuffer(pixelBuffer, options: nil, imageOut: &cgImage)
        guard let source = cgImage else { return nil }

        lock.lock()
        let snapshot = config
        lock.unlock()

        let frameSize = ImageSize(width: source.width, height: source.height)
        let active: LoadedFilter? = {
            if snapshot.isEffectivelyBypassed { return nil }
            return filters.first { $0.manifest.id == snapshot.filterID }
        }()

        var facePresent = false
        var anchors: AnchorSet?
        if active != nil {
            frameIndex += 1
            if frameIndex % 3 == 1 {
                let request = VNDetectFaceLandmarksRequest()
                try? vision.perform([request], on: pixelBuffer)
                let observed = (request.results ?? []).compactMap(VisionAdapter.observation(from:))
                let chosen = AnchorSolver.selectPrimary(from: observed, previous: previousFace)
                previousFace = chosen
                lastObservation = chosen
            }
            facePresent = lastObservation != nil
            if let observation = lastObservation {
                lastAnchors = smoother.smooth(
                    solver.solve(observation, imageSize: frameSize),
                    timestamp: timestamp)
            }
            anchors = lastAnchors
        } else {
            previousFace = nil
            lastObservation = nil
            lastAnchors = nil
            frameIndex = 0
            smoother.reset()
            visibility.reset()
        }

        let overlayAlpha = visibility.update(facePresent: facePresent, timestamp: timestamp)
        if active == nil { return source }
        return compositor.render(
            source: source,
            filter: active,
            anchors: anchors,
            overlayAlpha: overlayAlpha,
            intensity: snapshot.intensity) ?? source
    }
}
