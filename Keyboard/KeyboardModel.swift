import Foundation
import WisperCore

/// What the field's return key means. Apps choose it; the strip shows it so the user knows what a tap will do.
enum ReturnKey: String {
    case newline = "return", search, go, send, done, next, join

    var symbol: String {
        switch self {
        case .newline: return "return"
        case .search: return "magnifyingglass"
        case .go, .join: return "arrow.right"
        case .send: return "arrow.up"
        case .done: return "checkmark"
        case .next: return "arrow.right.to.line"
        }
    }

    var label: String {
        switch self {
        case .newline: return "Return"
        case .search: return "Search"
        case .go: return "Go"
        case .send: return "Send"
        case .done: return "Done"
        case .next: return "Next"
        case .join: return "Join"
        }
    }
}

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

    /// Whether the last dictation can still be taken back with one tap.
    @Published private(set) var canUndo = false

    /// What the return key does in the field being typed into, as the app asked for it.
    @Published var returnKey = ReturnKey.newline
    /// False when the app wants return disabled while its field is empty.
    @Published var returnIsEnabled = true

    var insertText: (String) -> Void = { _ in }
    var deleteBackward: () -> Void = {}
    /// The text before the cursor, as far as the app being typed into shares it.
    var textBeforeCursor: () -> String? = { nil }
    var tick: () -> Void = {}
    var openApp: () -> Void = {}

    private let instanceID = UUID()
    private var lastInserted: (text: String, at: Date)?
    private var deleteRepeat: Timer?
    private var deleteHeldSince: Date?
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
        levelPoll = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { [weak self] _ in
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
        deleteReleased()
        forgetLastDictation()
    }

    // MARK: Fixing mistakes

    /// The delete key went down: one character now, then repeating while it is held, as on the system keyboard.
    func deletePressed() {
        guard deleteRepeat == nil else { return }
        forgetLastDictation()
        tick()
        deleteBackward()
        let began = Date()
        deleteHeldSince = began
        deleteRepeat = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let since = self.deleteHeldSince else { return }
                let held = Date().timeIntervalSince(since)
                guard held >= 0.4 else { return }
                // After two seconds, whole words at a time.
                let count = held < 2 ? 1 : max(1, wordLength(before: self.textBeforeCursor() ?? ""))
                for _ in 0..<count { self.deleteBackward() }
            }
        }
    }

    /// Return: a new line, or whatever the field does with it (search, go, send).
    func returnTapped() {
        guard returnIsEnabled else { return }
        forgetLastDictation()
        tick()
        store?.log(.keyboard, "tap return (\(returnKey.rawValue))")
        insertText("\n")
    }

    func deleteReleased() {
        deleteRepeat?.invalidate()
        deleteRepeat = nil
        deleteHeldSince = nil
    }

    /// Takes back the last dictation, but only if it is still exactly what stands before the cursor.
    func undoTapped() {
        guard let last = lastInserted, textBeforeCursor()?.hasSuffix(last.text) == true else {
            forgetLastDictation()
            return
        }
        store?.log(.keyboard, "undo \(last.text.count) characters")
        tick()
        for _ in 0..<last.text.count { deleteBackward() }
        forgetLastDictation()
    }

    private func forgetLastDictation() {
        lastInserted = nil
        if canUndo { canUndo = false }
    }

    /// Undo is offered for a while, and never once the text before the cursor is no longer the dictation.
    private func reviewUndo(now: Date) {
        guard let last = lastInserted else { return }
        let age = now.timeIntervalSince(last.at)
        // The app being typed into reports the new text a moment after it is inserted.
        let stillThere = age < 1 || textBeforeCursor()?.hasSuffix(last.text) == true
        if age > 15 || !stillThere { forgetLastDictation() }
    }

    func recordTapped() {
        guard let store, pending == nil else { return }
        claimTheScreen(on: store)
        forgetLastDictation()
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
        reviewUndo(now: now)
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
            lastInserted = (result.text, now)
            canUndo = true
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
