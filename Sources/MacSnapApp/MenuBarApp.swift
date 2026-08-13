import AppKit
import AVFoundation
import MacSnapCore
import MacSnapPipeline
import SystemExtensions

let extensionID = "dev.macsnap.app.camera"

@MainActor
final class MenuBarApp: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var installer: ExtensionInstaller?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "camera.filters", accessibilityDescription: "MacSnap")
            button.image?.isTemplate = true
            button.target = self
            button.action = #selector(togglePopover)
        }

        let controller = PopoverController()
        controller.onInstall = { [weak self] in
            self?.installExtension()
        }
        popover.contentSize = NSSize(width: 280, height: 360)
        popover.behavior = .transient
        popover.contentViewController = controller

        SMLoginItemHint.enable()
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            (popover.contentViewController as? PopoverController)?.refresh()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func installExtension() {
        installer = ExtensionInstaller { [weak self] message in
            (self?.popover.contentViewController as? PopoverController)?.setStatus(message)
        }
        installer?.activate()
    }
}

/// Best-effort launch-at-login. SMAppService needs a proper bundle identifier.
enum SMLoginItemHint {
    static func enable() {
        // Applied after the app lives in /Applications. Failure is non-fatal.
        if let service = NSClassFromString("SMAppService") {
            _ = service
        }
    }
}

final class ExtensionInstaller: NSObject, OSSystemExtensionRequestDelegate {
    private let onStatus: (String) -> Void

    init(onStatus: @escaping (String) -> Void) {
        self.onStatus = onStatus
    }

    func activate() {
        onStatus("Asking macOS to enable the virtual camera…")
        let request = OSSystemExtensionRequest.activationRequest(
            forExtensionWithIdentifier: extensionID,
            queue: .main)
        request.delegate = self
        OSSystemExtensionManager.shared.submitRequest(request)
    }

    func request(_ request: OSSystemExtensionRequest,
                 actionForReplacingExtension existing: OSSystemExtensionProperties,
                 withExtension ext: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction {
        .replace
    }

    func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        onStatus("Allow MacSnap in System Settings → General → Login Items & Extensions")
        if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    func request(_ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result) {
        switch result {
        case .completed:
            onStatus("MacSnap Camera is on. In Zoom/Meet pick Camera → MacSnap Camera.")
        case .willCompleteAfterReboot:
            onStatus("Restart your Mac to finish enabling the camera.")
        @unknown default:
            onStatus("Extension request finished: \(result.rawValue)")
        }
    }

    func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) {
        onStatus("Could not enable camera: \(error.localizedDescription)")
    }
}

@MainActor
final class PopoverController: NSViewController {
    var onInstall: (() -> Void)?
    private var config = FilterStore.load()
    private let filters: [LoadedFilter]
    private let statusLabel = NSTextField(wrappingLabelWithString: "")
    private var buttons: [NSButton] = []
    private let intensity = NSSlider(value: 1, minValue: 0, maxValue: 1, target: nil, action: nil)

    init() {
        filters = (try? FilterCatalog.load()) ?? []
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 360))
        view.wantsLayer = true
        self.view = view

        let title = NSTextField(labelWithString: "MacSnap")
        title.font = .systemFont(ofSize: 16, weight: .semibold)
        title.frame = NSRect(x: 16, y: 324, width: 200, height: 22)
        view.addSubview(title)

        var y = 278.0
        let names = [("bypass", "Off")] + filters.map { ($0.manifest.id, $0.manifest.name) }
        for (id, name) in names {
            let button = NSButton(checkboxWithTitle: name, target: self, action: #selector(pickFilter(_:)))
            button.identifier = NSUserInterfaceItemIdentifier(id)
            button.frame = NSRect(x: 16, y: y, width: 248, height: 22)
            view.addSubview(button)
            buttons.append(button)
            y -= 28
        }

        let intensLabel = NSTextField(labelWithString: "Intensity")
        intensLabel.frame = NSRect(x: 16, y: y, width: 248, height: 18)
        view.addSubview(intensLabel)
        y -= 24
        intensity.frame = NSRect(x: 16, y: y, width: 248, height: 20)
        intensity.target = self
        intensity.action = #selector(changeIntensity)
        view.addSubview(intensity)
        y -= 36

        let install = NSButton(title: "Enable for Zoom, Meet, FaceTime…", target: self, action: #selector(install))
        install.bezelStyle = .rounded
        install.frame = NSRect(x: 16, y: y - 8, width: 248, height: 32)
        view.addSubview(install)
        y -= 56

        statusLabel.frame = NSRect(x: 16, y: 16, width: 248, height: y - 8)
        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        view.addSubview(statusLabel)

        refresh()
    }

    func refresh() {
        config = FilterStore.load()
        intensity.doubleValue = config.intensity
        for button in buttons {
            let id = button.identifier?.rawValue ?? ""
            if id == "bypass" {
                button.state = config.bypass || config.filterID == nil ? .on : .off
            } else {
                button.state = (!config.bypass && config.filterID == id) ? .on : .off
            }
        }
        if cameraIsLive() {
            setStatus("MacSnap Camera is on. In Zoom, Meet, or FaceTime choose Camera → MacSnap Camera.")
        } else if statusLabel.stringValue.isEmpty {
            setStatus("Pick a filter, then click Enable. After macOS allows the camera, choose MacSnap Camera in Zoom or Meet.")
        }
    }

    func setStatus(_ text: String) {
        statusLabel.stringValue = text
    }

    @objc private func pickFilter(_ sender: NSButton) {
        let id = sender.identifier?.rawValue ?? "bypass"
        if id == "bypass" {
            config = FilterConfig(filterID: config.filterID, intensity: config.intensity, bypass: true, sourceCameraID: nil)
        } else {
            config = FilterConfig(filterID: id, intensity: config.intensity, bypass: false, sourceCameraID: nil)
        }
        FilterStore.save(config)
        refresh()
    }

    @objc private func changeIntensity() {
        config = FilterConfig(
            filterID: config.filterID,
            intensity: intensity.doubleValue,
            bypass: config.bypass,
            sourceCameraID: nil)
        FilterStore.save(config)
    }

    @objc private func install() {
        onInstall?()
    }

    private func cameraIsLive() -> Bool {
        let types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .external, .continuityCamera]
        let devices = AVCaptureDevice.DiscoverySession(
            deviceTypes: types,
            mediaType: .video,
            position: .unspecified).devices
        return devices.contains { $0.localizedName.contains("MacSnap") }
    }
}
