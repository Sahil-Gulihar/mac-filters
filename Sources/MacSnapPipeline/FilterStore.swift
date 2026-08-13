import Foundation
import MacSnapCore

public enum FilterStore {
    public static let notifyName = "dev.macsnap.state-changed"

    public static var stateURL: URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/MacSnap")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("state.json")
    }

    public static func load() -> FilterConfig {
        guard let data = try? Data(contentsOf: stateURL),
              let config = try? JSONDecoder().decode(FilterConfig.self, from: data) else {
            return FilterConfig(filterID: "dog", intensity: 1, bypass: false, sourceCameraID: nil)
        }
        return config
    }

    public static func save(_ config: FilterConfig) {
        guard let data = try? JSONEncoder().encode(config) else { return }
        try? data.write(to: stateURL, options: .atomic)
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(notifyName as CFString),
            nil,
            nil,
            true)
    }

    public static func observe(_ handler: @escaping () -> Void) -> NSObjectProtocol {
        let observer = NotificationObserver(handler: handler)
        observer.start()
        return observer
    }
}

final class NotificationObserver: NSObject {
    private let handler: () -> Void

    init(handler: @escaping () -> Void) {
        self.handler = handler
    }

    func start() {
        let observer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            observer,
            { _, observer, _, _, _ in
                guard let observer else { return }
                Unmanaged<NotificationObserver>.fromOpaque(observer).takeUnretainedValue().handler()
            },
            FilterStore.notifyName as CFString,
            nil,
            .deliverImmediately)
    }

    deinit {
        CFNotificationCenterRemoveEveryObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque())
    }
}
