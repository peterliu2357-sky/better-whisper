import Foundation
import WisperCore

/// The keyboard's view of the app's dictation session.
@MainActor
final class KeyboardModel: ObservableObject {
    @Published private(set) var status = DictationStatus()
    @Published private(set) var isAppListening = false
    @Published private(set) var isOpeningApp = false
    @Published var hasFullAccess = false

    var insertText: (String) -> Void = { _ in }
    var openApp: () -> Void = {}

    private var store: SharedStore?
    private var statusObserver: DarwinNotifier?
    private var poll: Timer?

    /// Call when the keyboard appears. Shared storage is only reachable with Full Access.
    func start(hasFullAccess: Bool) {
        self.hasFullAccess = hasFullAccess
        guard hasFullAccess else { return }
        let store = SharedStore.appGroup
        store.keyboardHasFullAccess = true
        self.store = store
        statusObserver = DarwinNotifier(name: SharedConfig.statusNotification) { [weak self] in
            MainActor.assumeIsolated { self?.refresh() }
        }
        // The heartbeat goes stale silently when iOS suspends the app, so also poll.
        poll = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
    }

    func stop() {
        statusObserver = nil
        poll?.invalidate()
        poll = nil
    }

    func recordTapped() {
        guard let store else { return }
        let now = Date()
        switch recordTapAction(status: store.status, now: now) {
        case .openApp:
            isOpeningApp = true
            openApp()
        case .send(let kind):
            store.command = DictationCommand(kind: kind, issuedAt: now)
            DarwinNotifier.post(SharedConfig.commandNotification)
        case .wait:
            break
        }
    }

    private func refresh() {
        guard let store else { return }
        let now = Date()
        status = store.status
        isAppListening = status.isAppListening(now: now)
        if isAppListening { isOpeningApp = false }
        if let result = store.takeResult(now: now) {
            insertText(result.text)
        }
    }
}
