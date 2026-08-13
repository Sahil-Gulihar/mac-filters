import AppKit
import AVFoundation
import CoreMedia
import Foundation
import MacSnapCore
import QuartzCore
import VideoToolbox
import Vision

@main
enum MacSnapPreviewMain {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var session: PreviewSession?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
        do {
            session = try PreviewSession()
            session?.show()
        } catch {
            presentFatal("Could not start MacSnap Preview", detail: "\(error)")
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@MainActor
final class PreviewSession: NSObject {
    private let window: NSWindow
    private let frameView = PreviewFrameView()
    private let hud = NSTextField(labelWithString: "")
    private let capture = AVCaptureSession()
    private let sink = CaptureSink()
    private let processor: FrameProcessor
    private let filters: [LoadedFilter]
    private var filterIndex = 0
    private var bypass = false
    private var intensity: Double = 1.0

    init(filters loaded: [LoadedFilter]? = nil) throws {
        let filters = try loaded ?? FilterCatalog.load()
        if filters.isEmpty { throw PreviewError.noFilterPacks }
        self.filters = filters
        self.processor = FrameProcessor(filters: filters)

        let content = NSView(frame: NSRect(x: 0, y: 0, width: 960, height: 600))
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.black.cgColor

        frameView.frame = content.bounds
        frameView.autoresizingMask = [.width, .height]
        content.addSubview(frameView)

        hud.frame = NSRect(x: 16, y: 16, width: 928, height: 44)
        hud.autoresizingMask = [.width, .maxYMargin]
        hud.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        hud.textColor = .white
        hud.drawsBackground = false
        content.addSubview(hud)

        window = NSWindow(
            contentRect: content.frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false)
        window.title = "MacSnap Preview"
        window.contentView = content
        window.center()
        window.setFrameAutosaveName("MacSnapPreview")

        super.init()
        refreshHUD()
        sink.onImage = { [weak self] image in
            DispatchQueue.main.async {
                self?.frameView.show(image)
            }
        }
        try startCamera()
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKey(event) == true ? nil : event
        }
    }

    func show() {
        window.makeKeyAndOrderFront(nil)
    }

    private func startCamera() throws {
        capture.beginConfiguration()
        capture.sessionPreset = .vga640x480
        guard let device = AVCaptureDevice.default(for: .video) else {
            throw PreviewError.noCamera
        }
        let input = try AVCaptureDeviceInput(device: device)
        guard capture.canAddInput(input) else { throw PreviewError.noCamera }
        capture.addInput(input)

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        let queue = DispatchQueue(label: "macsnap.preview.frames", qos: .userInitiated)
        output.setSampleBufferDelegate(sink, queue: queue)
        guard capture.canAddOutput(output) else { throw PreviewError.noCamera }
        capture.addOutput(output)
        capture.commitConfiguration()
        sink.processor = processor

        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            DispatchQueue.main.async {
                if granted {
                    self?.capture.startRunning()
                } else {
                    presentFatal(
                        "Camera access denied",
                        detail: "System Settings → Privacy & Security → Camera → enable MacSnap Preview")
                }
            }
        }
    }

    @discardableResult
    private func handleKey(_ event: NSEvent) -> Bool {
        guard let chars = event.charactersIgnoringModifiers else { return false }
        switch chars {
        case "0":
            bypass.toggle()
        case "1"..."9":
            if let n = Int(chars), n >= 1, n <= filters.count {
                filterIndex = n - 1
                bypass = false
            }
        case "[", "-":
            intensity = max(0, intensity - 0.1)
        case "]", "=":
            intensity = min(1, intensity + 0.1)
        case "q":
            NSApp.terminate(nil)
        default:
            return false
        }
        processor.update(filterIndex: filterIndex, bypass: bypass, intensity: intensity)
        refreshHUD()
        return true
    }

    private func refreshHUD() {
        let names = filters.enumerated().map { idx, filter in
            let mark = (!bypass && idx == filterIndex) ? "●" : "○"
            return "\(idx + 1) \(mark) \(filter.manifest.name)"
        }.joined(separator: "   ")
        let mode = bypass ? "BYPASS" : filters[filterIndex].manifest.name
        hud.stringValue = "\(mode)   intensity \(Int((intensity * 10).rounded() * 10))%    \(names)    0 bypass   [ ] intensity   Q quit"
    }
}

final class CaptureSink: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    var processor: FrameProcessor?
    var onImage: ((CGImage) -> Void)?

    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let image = processor?.process(sampleBuffer) else { return }
        onImage?(image)
    }
}

final class FrameProcessor: @unchecked Sendable {
    private let filters: [LoadedFilter]
    private let lock = NSLock()
    private var filterIndex = 0
    private var bypass = false
    private var intensity: Double = 1.0

    private let vision = VNSequenceRequestHandler()
    private let solver = AnchorSolver()
    private var smoother = AnchorSmoother()
    private var visibility = FaceVisibility()
    private var previousFace: MacSnapCore.FaceObservation?
    private var lastObservation: MacSnapCore.FaceObservation?
    private var lastAnchors: AnchorSet?
    private var frameIndex = 0
    private let compositor = Compositor()

    init(filters: [LoadedFilter]) {
        self.filters = filters
    }

    func update(filterIndex: Int, bypass: Bool, intensity: Double) {
        lock.lock()
        self.filterIndex = filterIndex
        self.bypass = bypass
        self.intensity = intensity
        lock.unlock()
    }

    func process(_ sampleBuffer: CMSampleBuffer) -> CGImage? {
        guard let pixel = CMSampleBufferGetImageBuffer(sampleBuffer) else { return nil }
        var cgImage: CGImage?
        VTCreateCGImageFromCVPixelBuffer(pixel, options: nil, imageOut: &cgImage)
        guard let source = cgImage else { return nil }

        lock.lock()
        let index = filterIndex
        let isBypass = bypass
        let mix = intensity
        lock.unlock()

        let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        let frameSize = ImageSize(width: source.width, height: source.height)
        let active = (!isBypass && index >= 0 && index < filters.count) ? filters[index] : nil

        var facePresent = false
        var anchors: AnchorSet?
        if active != nil {
            frameIndex += 1
            // Same cadence as the product pipeline: detect every third frame,
            // keep feeding One-Euro every frame so motion stays smooth.
            if frameIndex % 3 == 1 {
                let request = VNDetectFaceLandmarksRequest()
                try? vision.perform([request], on: pixel)
                let observed = (request.results ?? []).compactMap(VisionAdapter.observation(from:))
                let chosen = AnchorSolver.selectPrimary(from: observed, previous: previousFace)
                previousFace = chosen
                lastObservation = chosen
            }
            facePresent = lastObservation != nil
            if let observation = lastObservation {
                let raw = solver.solve(observation, imageSize: frameSize)
                lastAnchors = smoother.smooth(raw, timestamp: timestamp)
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
        if active == nil {
            return source
        }
        return compositor.render(
            source: source,
            filter: active,
            anchors: anchors,
            overlayAlpha: overlayAlpha,
            intensity: mix) ?? source
    }
}

/// GPU-backed preview. Mirrors with a layer transform instead of redrawing.
final class PreviewFrameView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.contentsGravity = .resizeAspect
        layer?.isGeometryFlipped = false
        // Selfie mirror. Contents stay in camera space; only the layer is flipped.
        layer?.transform = CATransform3DMakeScale(-1, 1, 1)
    }

    required init?(coder: NSCoder) { nil }

    func show(_ image: CGImage) {
        layer?.contents = image
    }
}

@MainActor
func presentFatal(_ title: String, detail: String) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = detail
    alert.alertStyle = .critical
    alert.runModal()
    NSApp.terminate(nil)
}
