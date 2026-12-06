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
    @Published private(set) var levels = AudioLevels()
    /// When the user tapped stop, so the strip can show how long the model has been working.
    @Published private(set) var stoppedAt: Date?
    @Published var hasFullAccess = false

    var insertText: (String) -> Void = { _ in }
    var openApp: () -> Void = {}

    private let instanceID = UUID()
    private var loggedBeingInactive = false
    private var store: SharedStore?
    private var statusObserver: DarwinNotifier?
    private var poll: Timer?
    private var levelPoll: Timer?
    /// Set when a stop or cancel went unanswered: until the app's heartbeat moves again, its last
    /// status is not to be believed, and the next tap starts over instead of sending another stop.
    private var presumedDeadSince: Date?

    /// Call when the keyboard appears. Shared storage is only reachable with Full Access.
    func start(hasFullAccess: Bool) {
        self.hasFullAccess = hasFullAccess
        guard hasFullAccess else { return }
        let store = SharedStore.appGroup
        store.keyboardHasFullAccess = true
        store.activeKeyboardID = instanceID
        loggedBeingInactive = false
        store.log(.keyboard, "appeared (keyboard \(instanceID.uuidString.prefix(4)))")
        self.store = store
        beginPolling()
        refresh()
    }

    private func beginPolling() {
        poll?.invalidate()
        levelPoll?.invalidate()
        statusObserver = DarwinNotifier(name: SharedConfig.statusNotification) { [weak self] in
            MainActor.assumeIsolated { self?.refresh() }
        }
        // The heartbeat goes stale silently when iOS suspends the app, and a signal can be dropped, so also poll.
        poll = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        levelPoll = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshLevels() }
        }
    }

    /// A tap proves this keyboard is the one on screen, whatever iOS did or did not tell it about
    /// appearing: it collects the result, and it must be listening for it.
    private func claimTheScreen(on store: SharedStore) {
        if store.activeKeyboardID != instanceID {
            store.activeKeyboardID = instanceID
            store.log(.keyboard, "keyboard \(instanceID.uuidString.prefix(4)) was tapped, so it is the one on screen")
        }
        loggedBeingInactive = false
        if poll == nil {
            store.log(.keyboard, "keyboard \(instanceID.uuidString.prefix(4)) had stopped listening, restarted")
            beginPolling()
        }
    }

    func stop() {
        statusObserver = nil
        poll?.invalidate()
        poll = nil
        levelPoll?.invalidate()
        levelPoll = nil
        pending = nil
    }

    func recordTapped() {
        guard let store, pending == nil else { return }
        claimTheScreen(on: store)
        let now = Date()
        notice = nil
        let phase = store.status.phase
        let listening = store.isAppListening(now: now) && presumedDeadSince == nil
        guard let kind = recordTapCommand(phase: phase, appIsListening: listening) else {
            store.log(.keyboard, "tap record ignored: transcribing")
            return
        }
        store.log(.keyboard, "tap record -> \(kind.rawValue) (phase \(phase.rawValue), listening \(listening))")
        if kind == .stop { stoppedAt = now }
        send(kind, on: store, now: now, appWasListening: listening)
    }

    /// Throws the current recording away without transcribing it.
    func cancelTapped() {
        guard let store, pending == nil, status.phase == .recording else { return }
        claimTheScreen(on: store)
        store.log(.keyboard, "tap cancel")
        send(.cancel, on: store, now: Date())
    }

    private func send(_ kind: DictationCommand.Kind, on store: SharedStore, now: Date, appWasListening: Bool = true) {
        let command = DictationCommand(kind: kind, issuedAt: now)
        store.command = command
        pending = PendingCommand(command: command, appWasListening: appWasListening)
        DarwinNotifier.post(SharedConfig.commandNotification)
    }

    private func refresh() {
        guard let store else { return }
        let now = Date()
        status = store.status
        if let since = presumedDeadSince, let heartbeat = store.heartbeat, heartbeat > since {
            // It was only stalled. What it says counts again.
            store.log(.keyboard, "the app is answering again")
            presumedDeadSince = nil
            notice = nil
        }
        isAppListening = store.isAppListening(now: now) && presumedDeadSince == nil
        if status.phase == .transcribing, stoppedAt == nil { stoppedAt = now }
        if status.phase != .transcribing, pending?.command.kind != .stop { stoppedAt = nil }
        if isAppListening { isOpeningApp = false }
        followUp(on: store, now: now)
        guard store.activeKeyboardID == instanceID else {
            // Another keyboard appeared after this one: the user is typing somewhere else now.
            if !loggedBeingInactive {
                loggedBeingInactive = true
                store.log(.keyboard, "keyboard \(instanceID.uuidString.prefix(4)) is no longer the one on screen, leaving results alone")
            }
            return
        }
        if let result = store.takeResult(now: now) {
            store.log(.keyboard, "insert \(result.text.count) characters (keyboard \(instanceID.uuidString.prefix(4)))")
            insertText(result.text)
        }
    }

    private func refreshLevels() {
        guard let store, status.phase == .recording else {
            if !levels.bars.isEmpty { levels = AudioLevels() }
            return
        }
        let latest = store.levels
        if latest != levels { levels = latest }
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
            if waiting.command.kind == .start {
                // Nothing answered, so the app is not running. Only it can turn the microphone on.
                store.log(.keyboard, "start unanswered, opening the app")
                isOpeningApp = true
                openApp()
            } else {
                notice = "BetterWisper did not answer. Tap record to start again."
                presumedDeadSince = now
                store.log(.keyboard, "gave up on \(waiting.command.kind.rawValue)")
            }
        }
    }
}
