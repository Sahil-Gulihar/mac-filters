import AVFoundation
import CoreMedia
import CoreMediaIO
import CoreVideo
import Foundation
import IOKit.audio
import MacSnapCore
import MacSnapPipeline
import os.log

private let logger = Logger(subsystem: "dev.macsnap.camera", category: "extension")
private let width: Int32 = 640
private let height: Int32 = 480
private let fps: Int32 = 30

final class CameraProviderSource: NSObject, CMIOExtensionProviderSource {
    private(set) var provider: CMIOExtensionProvider!
    private let deviceSource: CameraDeviceSource

    override init() {
        deviceSource = CameraDeviceSource()
        super.init()
        provider = CMIOExtensionProvider(source: self, clientQueue: nil)
        do {
            try provider.addDevice(deviceSource.device)
        } catch {
            fatalError("Failed to add device: \(error)")
        }
    }

    func connect(to client: CMIOExtensionClient) throws {}
    func disconnect(from client: CMIOExtensionClient) {}

    var availableProperties: Set<CMIOExtensionProperty> { [.providerManufacturer] }

    func providerProperties(forProperties properties: Set<CMIOExtensionProperty>) throws -> CMIOExtensionProviderProperties {
        let props = CMIOExtensionProviderProperties(dictionary: [:])
        if properties.contains(.providerManufacturer) {
            props.manufacturer = "MacSnap"
        }
        return props
    }

    func setProviderProperties(_ providerProperties: CMIOExtensionProviderProperties) throws {}
}

final class CameraDeviceSource: NSObject, CMIOExtensionDeviceSource, AVCaptureVideoDataOutputSampleBufferDelegate {
    private(set) var device: CMIOExtensionDevice!
    private var streamSource: CameraStreamSource!
    private var clientCount: UInt32 = 0
    private var formatDescription: CMFormatDescription!
    private var bufferPool: CVPixelBufferPool!
    private let capture = AVCaptureSession()
    private let captureQueue = DispatchQueue(label: "dev.macsnap.camera.capture", qos: .userInitiated)
    private var processor: FrameProcessor?
    private var stateObserver: NSObjectProtocol?
    private let lock = NSLock()

    override init() {
        super.init()
        let id = UUID()
        device = CMIOExtensionDevice(
            localizedName: "MacSnap Camera",
            deviceID: id,
            legacyDeviceID: id.uuidString,
            source: self)

        CMVideoFormatDescriptionCreate(
            allocator: kCFAllocatorDefault,
            codecType: kCVPixelFormatType_32BGRA,
            width: width,
            height: height,
            extensions: nil,
            formatDescriptionOut: &formatDescription)

        let attrs: NSDictionary = [
            kCVPixelBufferWidthKey: width,
            kCVPixelBufferHeightKey: height,
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            kCVPixelBufferIOSurfacePropertiesKey: [:]
        ]
        CVPixelBufferPoolCreate(kCFAllocatorDefault, nil, attrs, &bufferPool)

        let format = CMIOExtensionStreamFormat(
            formatDescription: formatDescription,
            maxFrameDuration: CMTime(value: 1, timescale: fps),
            minFrameDuration: CMTime(value: 1, timescale: fps),
            validFrameDurations: nil)
        streamSource = CameraStreamSource(
            localizedName: "MacSnap.Video",
            streamID: UUID(),
            streamFormat: format,
            device: device)
        do {
            try device.addStream(streamSource.stream)
        } catch {
            fatalError("Failed to add stream: \(error)")
        }

        if let filters = try? FilterCatalog.load() {
            processor = FrameProcessor(filters: filters, config: FilterStore.load())
        }
        stateObserver = FilterStore.observe { [weak self] in
            self?.processor?.apply(FilterStore.load())
        }
    }

    var availableProperties: Set<CMIOExtensionProperty> { [.deviceTransportType, .deviceModel] }

    func deviceProperties(forProperties properties: Set<CMIOExtensionProperty>) throws -> CMIOExtensionDeviceProperties {
        let props = CMIOExtensionDeviceProperties(dictionary: [:])
        if properties.contains(.deviceTransportType) {
            props.transportType = kIOAudioDeviceTransportTypeVirtual
        }
        if properties.contains(.deviceModel) {
            props.model = "MacSnap"
        }
        return props
    }

    func setDeviceProperties(_ deviceProperties: CMIOExtensionDeviceProperties) throws {}

    func startStreaming() {
        lock.lock()
        clientCount += 1
        let shouldStart = clientCount == 1
        lock.unlock()
        guard shouldStart else { return }

        processor?.apply(FilterStore.load())
        captureQueue.async { [weak self] in
            self?.startCapture()
        }
    }

    func stopStreaming() {
        lock.lock()
        if clientCount > 0 { clientCount -= 1 }
        let shouldStop = clientCount == 0
        lock.unlock()
        guard shouldStop else { return }
        captureQueue.async { [weak self] in
            self?.capture.stopRunning()
        }
    }

    private func startCapture() {
        if capture.inputs.isEmpty {
            capture.beginConfiguration()
            capture.sessionPreset = .vga640x480
            guard let cam = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: cam),
                  capture.canAddInput(input) else {
                logger.error("No physical camera")
                capture.commitConfiguration()
                return
            }
            capture.addInput(input)
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            output.setSampleBufferDelegate(self, queue: captureQueue)
            if capture.canAddOutput(output) {
                capture.addOutput(output)
            }
            capture.commitConfiguration()
        }
        if !capture.isRunning {
            capture.startRunning()
        }
    }

    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let pixel = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        guard let rendered = processor?.process(pixelBuffer: pixel, timestamp: timestamp) else {
            send(pixelBuffer: pixel, timestamp: sampleBuffer.presentationTimeStamp)
            return
        }
        send(image: rendered, timestamp: sampleBuffer.presentationTimeStamp)
    }

    private func send(image: CGImage, timestamp: CMTime) {
        var pixelBuffer: CVPixelBuffer?
        let err = CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(
            kCFAllocatorDefault, bufferPool,
            [kCVPixelBufferPoolAllocationThresholdKey: 5] as NSDictionary,
            &pixelBuffer)
        guard err == 0, let pixelBuffer else { return }
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        if let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(pixelBuffer),
            width: Int(width),
            height: Int(height),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue
                | CGImageAlphaInfo.premultipliedFirst.rawValue) {
            ctx.interpolationQuality = .low
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: Int(width), height: Int(height)))
        }
        send(pixelBuffer: pixelBuffer, timestamp: timestamp)
    }

    private func send(pixelBuffer: CVPixelBuffer, timestamp: CMTime) {
        var sbuf: CMSampleBuffer?
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: fps),
            presentationTimeStamp: timestamp,
            decodeTimeStamp: .invalid)
        let err = CMSampleBufferCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            dataReady: true,
            makeDataReadyCallback: nil,
            refcon: nil,
            formatDescription: formatDescription,
            sampleTiming: &timing,
            sampleBufferOut: &sbuf)
        guard err == 0, let sbuf else { return }
        streamSource.stream.send(
            sbuf,
            discontinuity: [],
            hostTimeInNanoseconds: UInt64(timestamp.seconds * Double(NSEC_PER_SEC)))
    }
}

final class CameraStreamSource: NSObject, CMIOExtensionStreamSource {
    private(set) var stream: CMIOExtensionStream!
    let device: CMIOExtensionDevice
    private let streamFormat: CMIOExtensionStreamFormat
    var activeFormatIndex: Int = 0

    init(localizedName: String, streamID: UUID, streamFormat: CMIOExtensionStreamFormat, device: CMIOExtensionDevice) {
        self.device = device
        self.streamFormat = streamFormat
        super.init()
        stream = CMIOExtensionStream(
            localizedName: localizedName,
            streamID: streamID,
            direction: .source,
            clockType: .hostTime,
            source: self)
    }

    var formats: [CMIOExtensionStreamFormat] { [streamFormat] }
    var availableProperties: Set<CMIOExtensionProperty> { [.streamActiveFormatIndex, .streamFrameDuration] }

    func streamProperties(forProperties properties: Set<CMIOExtensionProperty>) throws -> CMIOExtensionStreamProperties {
        let props = CMIOExtensionStreamProperties(dictionary: [:])
        if properties.contains(.streamActiveFormatIndex) {
            props.activeFormatIndex = 0
        }
        if properties.contains(.streamFrameDuration) {
            props.frameDuration = CMTime(value: 1, timescale: fps)
        }
        return props
    }

    func setStreamProperties(_ streamProperties: CMIOExtensionStreamProperties) throws {
        if let index = streamProperties.activeFormatIndex {
            activeFormatIndex = index
        }
    }

    func authorizedToStartStream(for client: CMIOExtensionClient) -> Bool { true }

    func startStream() throws {
        (device.source as? CameraDeviceSource)?.startStreaming()
    }

    func stopStream() throws {
        (device.source as? CameraDeviceSource)?.stopStreaming()
    }
}
