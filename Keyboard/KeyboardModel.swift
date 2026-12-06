import Foundation
import WisperCore

/// The keyboard's view of the app's dictation session.
@MainActor
final class KeyboardModel: ObservableObject {
    @Published private(set) var status = DictationStatus()
    @Published private(set) var isAppListening = false
    @Published private(set) var isOpeningApp = false
    /// The command the app has not confirmed yet.
    @Published private(set) var pending: PendingCommand?
    @Published private(set) var notice: String?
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
        store.log(.keyboard, "appeared")
        self.store = store
        statusObserver = DarwinNotifier(name: SharedConfig.statusNotification) { [weak self] in
            MainActor.assumeIsolated { self?.refresh() }
        }
        // The heartbeat goes stale silently when iOS suspends the app, and a signal can be dropped, so also poll.
        poll = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
    }

    func stop() {
        statusObserver = nil
        poll?.invalidate()
        poll = nil
        pending = nil
    }

    func recordTapped() {
        guard let store, pending == nil else { return }
        let now = Date()
        notice = nil
        let action = recordTapAction(status: store.status, now: now)
        store.log(.keyboard, "tap record -> \(action)")
        switch action {
        case .openApp:
            isOpeningApp = true
            openApp()
        case .send(let kind):
            let command = DictationCommand(kind: kind, issuedAt: now)
            store.command = command
            pending = PendingCommand(command: command)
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
        followUp(on: store, now: now)
        if let result = store.takeResult(now: now) {
            store.log(.keyboard, "insert \(result.text.count) characters")
            insertText(result.text)
        }
    }

    private func followUp(on store: SharedStore, now: Date) {
        guard var waiting = pending else { return }
        switch waiting.step(status: status, now: now) {
        case .acknowledged:
            pending = nil
        case .wait:
            break
        case .repost:
            waiting.posts += 1
            pending = waiting
            store.log(.keyboard, "no answer to \(waiting.command.kind.rawValue), signal \(waiting.posts)")
            DarwinNotifier.post(SharedConfig.commandNotification)
        case .giveUp:
            pending = nil
            notice = "BetterWisper did not answer. Tap record to open it."
            store.log(.keyboard, "gave up on \(waiting.command.kind.rawValue)")
        }
    }
}
