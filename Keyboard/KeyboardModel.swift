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

    /// What the return key does in the field being typed into, as the app asked for it.
    @Published var returnKey = ReturnKey.newline
    /// False when the app wants return disabled while its field is empty.
    @Published var returnIsEnabled = true

    /// Whether the keys are shown under the bar. Kept in shared storage, so it is the same in every app.
    @Published private(set) var isExpanded = false
    /// The layer and shift state of the keys.
    @Published private(set) var typing = Typing()
    /// What the field asks for: capitals at the start of sentences, of words, always or never.
    var capitalization = Capitalization.sentences
    /// A field for numbers starts on the number keys.
    var fieldWantsNumbers = false {
        didSet { if fieldWantsNumbers != oldValue { typing = Typing(startingLayer: fieldWantsNumbers ? .numbers : .letters) } }
    }

    var insertText: (String) -> Void = { _ in }
    var deleteBackward: () -> Void = {}
    /// The text before the cursor, as far as the app being typed into shares it.
    var textBeforeCursor: () -> String? = { nil }
    var tick: () -> Void = {}
    var openApp: () -> Void = {}

    private let instanceID = UUID()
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
        let expanded = store.keyboardIsExpanded
        if isExpanded != expanded { isExpanded = expanded }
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
    }

    // MARK: Fixing mistakes

    /// The delete key went down: one character now, then repeating while it is held, as on the system keyboard.
    func deletePressed() {
        guard deleteRepeat == nil else { return }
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
        tick()
        store?.log(.keyboard, "tap return (\(returnKey.rawValue))")
        insertText("\n")
    }

    func deleteReleased() {
        deleteRepeat?.invalidate()
        deleteRepeat = nil
        deleteHeldSince = nil
    }

    // MARK: Keys

    /// Shows or hides the keys. It stays that way, here and in every other app, until tapped again.
    func toggleExpanded() {
        isExpanded.toggle()
        store?.keyboardIsExpanded = isExpanded
        store?.log(.keyboard, isExpanded ? "keys shown" : "keys hidden")
        if isExpanded { fieldChanged() }
    }

    /// A key was tapped. Delete is not among them: it has its own press and release, to repeat while held.
    func keyTapped(_ action: KeyAction) {
        if case .returnKey = action {
            guard returnIsEnabled else { return }
            _ = typing.tap(action, before: textBeforeCursor(), capitalization: capitalization, now: Date())
            store?.log(.keyboard, "key return (\(returnKey.rawValue))")
            insertText("\n")
            return
        }
        for edit in typing.tap(action, before: textBeforeCursor(), capitalization: capitalization, now: Date()) {
            switch edit {
            case .insert(let text): insertText(text)
            case .delete(let count): for _ in 0..<count { deleteBackward() }
            }
        }
    }

    /// The text or the cursor changed, or another field got the keyboard: the next letter may need a capital.
    func fieldChanged() {
        var next = typing
        next.textChanged(before: textBeforeCursor(), capitalization: capitalization)
        if next != typing { typing = next }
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
