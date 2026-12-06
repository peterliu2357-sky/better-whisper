import Foundation

/// Cross-process signal between the app and the keyboard. Carries no payload:
/// the receiver reads `SharedStore` when it fires.
public final class DarwinNotifier {
    private let name: CFString
    private let handler: () -> Void

    public static func post(_ name: String) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(name as CFString), nil, nil, true
        )
    }

    /// Calls `handler` on the main queue until the notifier is released.
    public init(name: String, handler: @escaping () -> Void) {
        self.name = name as CFString
        self.handler = handler
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            { _, observer, _, _, _ in
                guard let observer else { return }
                let notifier = Unmanaged<DarwinNotifier>.fromOpaque(observer).takeUnretainedValue()
                DispatchQueue.main.async { [handler = notifier.handler] in handler() }
            },
            self.name, nil, .deliverImmediately
        )
    }

    deinit {
        CFNotificationCenterRemoveObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            CFNotificationName(name), nil
        )
    }
}
