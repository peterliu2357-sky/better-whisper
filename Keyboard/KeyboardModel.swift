import Foundation
import QuartzCore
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

/// A dictation made without the app: recorded and transcribed inside the keyboard.
@MainActor
protocol LocalDictation: AnyObject {
    /// `failed` is called when no recording could be started or it broke off.
    func start(mode: String, onLevels: @escaping (AudioLevels) -> Void, failed: @escaping (String) -> Void)
    /// Ends the recording and hands back its text, or what went wrong.
    func finish(_ done: @escaping (String?, String?) -> Void)
    func cancel()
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
    @Published private(set) var isExpanded = false {
        didSet { if isExpanded != oldValue { expansionChanged(isExpanded) } }
    }
    /// The keys came or went. Called once the change is made: laying out the keyboard during the announcement
    /// would draw the bar as it was, and leave it so.
    var expansionChanged: (Bool) -> Void = { _ in }
    /// The layer and shift state of the keys. Not published: the dictation bar does not depend on it,
    /// and would draw itself again for every letter.
    private(set) var typing = Typing() {
        didSet { if typing.layer != oldValue.layer || typing.shift != oldValue.shift { typingChanged() } }
    }
    /// The keys have to look different now.
    var typingChanged: () -> Void = {}
    /// What the field asks for: capitals at the start of sentences, of words, always or never.
    var capitalization = Capitalization.sentences {
        didSet { if capitalization != oldValue { settledFor = nil } }
    }
    /// A field for numbers starts on the number keys.
    var fieldWantsNumbers = false {
        didSet { if fieldWantsNumbers != oldValue { settledFor = nil; typing = Typing(startingLayer: fieldWantsNumbers ? .numbers : .letters) } }
    }

    /// The keys it adds beside the space bar.
    var fieldKeys = FieldKeys.plain {
        didSet { if fieldKeys != oldValue { typingChanged() } }
    }

    var insertText: (String) -> Void = { _ in }
    var deleteBackward: () -> Void = {}
    /// The text before the cursor, as far as the app being typed into shares it.
    var textBeforeCursor: () -> String? = { nil }
    var textAfterCursor: () -> String? = { nil }
    var fieldHasText: () -> Bool = { false }
    /// Moves the cursor by so many UTF-16 units.
    var moveCursor: (Int) -> Void = { _ in }
    /// How wide the app most likely draws its lines, and a character in them. No app tells.
    var lineWidth: () -> Double = { 400 }
    var characterWidth: (Character) -> Double = { _ in 8 }
    var tick: () -> Void = {}
    var openApp: () -> Void = {}
    /// Records and transcribes inside the keyboard. Only used while the experiment is switched on in the app.
    var local: LocalDictation?
    /// A dictation the keyboard is recording or transcribing by itself.
    @Published private(set) var localIsBusy = false
    var recordsByItself: Bool { local != nil || prepareLocal != nil }
    /// Sets up `local`. The page that records costs a keyboard that has just come up a moment, so it is made
    /// a little after the keys are there, or at the first tap on record if that comes sooner.
    var prepareLocal: (() -> Void)?

    private let instanceID = UUID()
    private var deleteRepeat: Timer?
    /// How far a held delete key has come, and when its last step was due.
    private var deleteStep = 0
    private var deleteDue = Date()
    /// Words of the last step that the app had not told yet.
    private var deleteOwed = 0
    private var loggedBeingInactive = false
    private var store: SharedStore?
    private var statusObserver: DarwinNotifier?
    private var poll: StatusWatch?
    /// Only there while the user has typing recorded.
    private(set) var recorder: StrokeRecorder? {
        didSet { if (recorder == nil) != (oldValue == nil) { recorderChanged() } }
    }
    var recorderChanged: () -> Void = {}
    /// Nothing typed into such a field is recorded.
    var fieldHoldsSecrets = false {
        didSet { if fieldHoldsSecrets != oldValue { recorder?.forget(); recorderChanged() } }
    }
    private var levelPoll: Timer?
    /// The text before the cursor as these keys have left it. The app being typed into hears of every key
    /// a moment later and reports back later still, so while someone types, what it says is old.
    private var typed: (text: String, at: CFTimeInterval)?
    private var recheckIsDue = false
    /// The text shift was last settled for. Until the text is another one, shift is how the user wants it.
    private var settledFor: String?
    /// The app has caught up after this long without a key.
    private static let settling: CFTimeInterval = 0.4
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
        poll?.stop()
        statusObserver = DarwinNotifier(name: SharedConfig.statusNotification) { [weak self] in
            MainActor.assumeIsolated { self?.refresh() }
        }
        // The heartbeat goes stale silently when iOS suspends the app, and a signal can be dropped, so also poll.
        // It looks from a thread of its own, and comes to this one, where the keys are, only with news.
        guard let store else { return }
        poll = StatusWatch(store: store, keyboard: instanceID) { [weak self] in
            MainActor.assumeIsolated {
                // It may have been on its way when the keyboard went off screen.
                guard let self, self.poll != nil else { return }
                TypingProbe.measure("poll") { self.refresh() }
            }
        }
    }

    /// The waveform is drawn while recording, and only then is there anything to read for it.
    private func pollLevels(_ wanted: Bool) {
        guard wanted != (levelPoll != nil) else { return }
        levelPoll?.invalidate()
        levelPoll = wanted ? Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshLevels() }
        } : nil
        if !wanted { refreshLevels() }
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
        recorder?.write()
        statusObserver = nil
        poll?.stop()
        poll = nil
        pollLevels(false)
        pending = nil
        deleteReleased()
    }

    // MARK: Fixing mistakes

    /// The delete key went down: one character now, then repeating while it is held, as on the system keyboard.
    func deletePressed() {
        guard deleteRepeat == nil else { return }
        tick()
        typing.deleteWasPressed()
        corrected = nil
        delete(1)
        deleteStep = 0
        deleteOwed = 0
        deleteDue = Date()
        waitToDeleteMore()
    }

    private func waitToDeleteMore() {
        let wait = DeleteHold.wait(after: deleteStep)
        deleteDue += wait
        // After a hold-up it goes on at its own pace, rather than catching up all at once.
        if deleteDue < Date() { deleteDue = Date() + wait }
        let timer = Timer(fire: deleteDue, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.deleteRepeat != nil else { return }
                self.deleteStep += 1
                self.deleteMore(words: DeleteHold.words(at: self.deleteStep))
                self.waitToDeleteMore()
                if self.deleteOwed > 0 { self.deleteWhatIsOwed() }
            }
        }
        deleteRepeat = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    /// By now the app tells what comes before the words that went.
    private func deleteWhatIsOwed() {
        let step = deleteStep
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self, self.deleteRepeat != nil, self.deleteStep == step else { return }
            self.deleteMore(words: self.deleteOwed)
        }
    }

    private func deleteMore(words: Int) {
        guard words > 0 else { return delete(1) }
        // All words from one reading: the app has not caught up with the first when the second goes.
        var known = before ?? ""
        var (taken, missing) = wordLengths(words, in: known)
        // What these keys remember may begin in the middle of a word, so the app is asked for more.
        if taken >= known.count, let all = textBeforeCursor(), all.count > known.count, all.hasSuffix(known) {
            known = all
            remember(all)
            (taken, missing) = wordLengths(words, in: known)
        }
        delete(max(1, taken))
        deleteOwed = missing
    }

    /// The characters of the last words, and how many words are not in `text`. Apps may tell no more than the current
    /// sentence: a space at its start is only the end of a word.
    private func wordLengths(_ words: Int, in text: String) -> (taken: Int, missing: Int) {
        var rest = text
        for found in 0..<words {
            let length = wordLength(before: rest, tidyingUp: fieldTidiesUp)
            if length >= rest.count, rest.allSatisfy(\.isWhitespace) { return (text.count, words - found) }
            rest = String(rest.dropLast(length))
        }
        return (text.count - rest.count, 0)
    }

    /// Return: a new line, or whatever the field does with it (search, go, send).
    func returnTapped() {
        guard returnIsEnabled else { return }
        tick()
        insert("\n")
        store?.log(.keyboard, "tap return (\(returnKey.rawValue))")
    }

    func deleteReleased() {
        guard deleteRepeat != nil else { return }
        deleteRepeat?.invalidate()
        deleteRepeat = nil
        // Deleting back to the start of a sentence brings the capital back.
        if let typed { settleShift(for: typed.text) }
    }

    // MARK: Moving the cursor

    private var walk: CursorWalk?
    /// On the way to where the app tells more of its text.
    private var reading: Task<Void, Never>?
    private var cursorFingerIsDown = false
    /// After this long the app has followed a step of the cursor, and tells what is around it now.
    private static let following = Duration.milliseconds(35)

    /// The space bar is held: the finger moves the cursor until it lifts.
    func cursorPressed() {
        tick()
        typed = nil
        reading?.cancel()
        reading = nil
        cursorFingerIsDown = true
        let before = textBeforeCursor() ?? "", after = textAfterCursor() ?? ""
        if before.isEmpty, after.isEmpty, fieldHasText() {
            // It does not tell its text at all. The cursor still goes about as far as the finger.
            let unknown = String(repeating: "n", count: 500)
            walk = CursorWalk(before: unknown, after: unknown, lineWidth: .infinity, width: characterWidth)
            walk?.startIsKnown = true
            walk?.endIsKnown = true
        } else {
            walk = CursorWalk(before: before, after: after, lineWidth: lineWidth(), width: characterWidth)
            walk?.startIsKnown = before.isEmpty
        }
        store?.log(.keyboard, "space held to move the cursor (\(before.count) characters known before it, \(after.count) after)")
    }

    func cursorMoved(dx: Double, dy: Double, seconds: TimeInterval) {
        walk?.slide(dx: dx, dy: dy, seconds: seconds)
        follow()
    }

    private func follow() {
        guard reading == nil, walk != nil else { return }
        if let side = walk?.lacks() {
            reading = Task { [weak self] in
                await self?.readMore(side)
                guard let self, !Task.isCancelled else { return }
                self.reading = nil
                self.follow()
                if !self.cursorFingerIsDown, self.reading == nil { self.leaveCursor() }
            }
        } else if let way = walk?.follow() {
            send(way)
        }
    }

    private func send(_ way: Int?) {
        guard let way, way != 0 else { return }
        undoable = nil
        moveCursor(way)
    }

    /// Apps tell little more than the sentence around the cursor, so for more of it the cursor has to go there.
    private func readMore(_ side: CursorWalk.Side) async {
        func settled() async -> Bool {
            try? await Task.sleep(for: Self.following)
            return !Task.isCancelled && walk != nil
        }
        switch side {
        case .before:
            send(walk?.goToStart())
            guard await settled() else { return }
            // An app that is slower still tells of the place before.
            for _ in 0..<5 where !startIsAhead { guard await settled() else { return } }
            let before = textBeforeCursor() ?? ""
            if before.isEmpty || !startIsAhead { walk?.startIsKnown = true } else { walk?.prepend(before) }
        case .after:
            send(walk?.goToEnd())
            guard await settled() else { return }
            if let after = textAfterCursor(), !after.isEmpty { walk?.append(after); return }
            // Nothing is told both at the end of the text and at that of a paragraph, so see whether a step further
            // leads over a line break. After empty lines that looks the same, until seen from before them.
            let breaks = walk?.text.reversed().prefix { $0.isNewline }.count ?? 0
            moveCursor(1)
            guard await settled() else { return }
            if breaks > 0 {
                moveCursor(-breaks)
                guard await settled() else { return }
            }
            let isBreak = textBeforeCursor()?.last?.isNewline == true
            if isBreak { walk?.append("\n") } else { walk?.endIsKnown = true }
            walk?.stepped(by: isBreak ? 1 - breaks : -breaks)
        }
    }

    /// The app tells that the cursor is where what is known begins.
    private var startIsAhead: Bool {
        guard let first = walk?.text.first else { return true }
        let after = textAfterCursor() ?? ""
        return first.isNewline ? after.isEmpty || after.first?.isNewline == true : after.first == first
    }

    func cursorReleased() {
        cursorFingerIsDown = false
        if reading == nil { leaveCursor() }
    }

    private func leaveCursor() {
        guard walk != nil else { return }
        walk = nil
        // The app reports the last step a moment later.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.fieldChanged() }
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
    /// The text goes out first; the keys and the log come after it.
    func keyTapped(_ action: KeyAction) {
        if case .returnKey = action, !returnIsEnabled { return }
        let correction = correct(atThe: action)
        var next = typing
        let edits = next.tap(action, before: before, capitalization: capitalization, punctuation: punctuation, now: Date())
        for edit in edits {
            switch edit {
            case .insert(let text): insert(text)
            case .delete(let count): delete(count)
            }
        }
        if case .returnKey = action { insert("\n") }
        typing = next
        if let correction, let before { corrected = (correction, before) }
        if case .returnKey = action { store?.log(.keyboard, "key return (\(returnKey.rawValue))") }
    }

    // MARK: Corrections

    /// Knows what a mistyped word was meant to be. Without it words stay as they are.
    var corrector: Corrector?
    /// Asked for the corrector when a word ends and there is none yet.
    var correctorIsNeeded: (() -> Void)?
    /// The correction made where the last word ended, and the text right after it.
    private var corrected: (Corrector.Correction, text: String)?

    /// The last correction as it was typed, and how many characters these keys have put after the word it left.
    /// Below none, the user has deleted into that word.
    private var undoable: (typed: String, after: Int)?
    /// What the user typed where they then deleted into the correction of it. Deleting anything else says nothing.
    /// Typing one of these again means it: as on the system keyboard it then stays, and is left alone from then on.
    private var doubted: Set<String> = []
    /// Told the words the user insists on, to remember them for the next time the keyboard starts.
    var wordsWereKept: ((Set<String>) -> Void)?

    /// A key that ends a word corrects it first.
    private func correct(atThe action: KeyAction) -> Corrector.Correction? {
        switch action {
        case .space, .returnKey: break
        case .character(let text), .text(let text): guard Corrector.endsWord(text) else { return nil }
        default: return nil
        }
        // This word may show that the correction of the last one was half of a mistake: "thed og".
        let last = corrected?.0
        corrected = nil
        guard fieldIsProse else { return nil }
        if corrector == nil { correctorIsNeeded?() }
        guard let corrector, let before,
              let correction = (TypingProbe.measure("correct") { corrector.correction(of: String(before.suffix(80)), after: last) }) else { return nil }
        let typed = correction.typed.lowercased()
        if doubted.remove(typed) != nil {
            for word in typed.split(separator: " ") { self.corrector?.kept.insert(String(word)) }
            wordsWereKept?(self.corrector?.kept ?? [])
            return nil
        }
        // Taking the typed word out is not the user deleting it.
        undoable = nil
        delete(correction.typed.count)
        insert(correction.meant)
        undoable = (typed, 0)
        return correction
    }

    /// The text or the cursor changed, or another field got the keyboard: the next letter may need a capital.
    func fieldChanged() {
        if let typed {
            let quiet = CACurrentMediaTime() - typed.at
            guard quiet >= Self.settling else {
                // Most likely this is the app reporting a key from a moment ago. Look once the typing pauses.
                guard !recheckIsDue else { return }
                recheckIsDue = true
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.settling - quiet + 0.01) { [weak self] in
                    self?.recheckIsDue = false
                    self?.fieldChanged()
                }
                return
            }
            self.typed = nil
        }
        let before = textBeforeCursor()
        guard !isSettled(for: before ?? "") else { return }
        // The text or the cursor is not where these keys left it: a delete now is not about the last correction.
        undoable = nil
        settleShift(for: before)
    }

    private func settleShift(for before: String?) {
        settledFor = before ?? ""
        var next = typing
        next.textChanged(before: before, capitalization: capitalization)
        if next != typing { typing = next }
    }

    /// The app may tell less of the text than these keys remember, or more.
    private func isSettled(for text: String) -> Bool {
        guard let settledFor else { return false }
        let length = min(settledFor.count, text.count)
        return length == 0 ? settledFor.count == text.count : settledFor.suffix(length) == text.suffix(length)
    }

    /// Whether the keys may go by what was typed. Off in fields for addresses, numbers and codes, and where the
    /// app wants no corrections: there the likelier letter is not the one that is meant.
    var fieldIsProse = true

    /// Whether the field takes curly quotes and long dashes.
    var punctuation = SmartPunctuation.off

    /// Whether the field closes the gap where a word was cut out. An app has to ask for it not to.
    var fieldTidiesUp = true

    /// The letters of the word being typed, as far as these keys know without asking the app, which would take time
    /// for every key. Nil where they are not to go by it.
    var word: String? { fieldIsProse ? settledFor.flatMap(LetterOdds.word) : nil }

    /// The text before the cursor: from these keys while they are being used, otherwise from the app.
    private var before: String? {
        // When these keys have deleted all they knew of, the app knows what comes before it.
        if let typed, !typed.text.isEmpty, deleteRepeat != nil || CACurrentMediaTime() - typed.at < Self.settling { return typed.text }
        return textBeforeCursor()
    }

    private func insert(_ text: String) {
        let before = before ?? ""
        insertText(text)
        undoable?.after += text.count
        // The end of it is all that the rules look at.
        remember(String((before + text).suffix(200)))
    }

    private func delete(_ count: Int) {
        let before = before
        for _ in 0..<count { deleteBackward() }
        if let last = undoable {
            undoable = last.after >= count ? (last.typed, last.after - count) : nil
            if last.after < count { doubted.insert(last.typed) }
        }
        // Where the app does not tell its text, there is nothing to take a character from.
        if let before { remember(String(before.dropLast(count))) } else { typed = nil }
    }

    private func remember(_ text: String) {
        typed = (text, CACurrentMediaTime())
        settledFor = text
    }

    func recordTapped() {
        guard let store, pending == nil else { return }
        claimTheScreen(on: store)
        let now = Date()
        notice = nil
        // The keyboard records and transcribes by itself. Nothing is asked of the app.
        if local == nil { prepareLocal?() }
        if local != nil {
            localTapped(mode: "", on: store, now: now)
            return
        }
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
        if localIsBusy, status.phase == .recording {
            local?.cancel()
            localIsBusy = false
            status.phase = .idle
            levels = AudioLevels()
            return
        }
        guard let store, pending == nil, status.phase == .recording else { return }
        claimTheScreen(on: store)
        store.log(.keyboard, "tap cancel")
        send(.cancel, on: store, now: Date())
    }

    private func send(_ kind: DictationCommand.Kind, on store: SharedStore, now: Date, appWasListening: Bool = true) {
        let command = DictationCommand(kind: kind, issuedAt: now)
        store.command = command
        pending = PendingCommand(command: command, appWasListening: appWasListening)
        poll?.isBusy = true
        DarwinNotifier.post(SharedConfig.commandNotification)
    }

    /// One tap starts a recording made by the keyboard itself, the next ends it and has it transcribed here.
    private func localTapped(mode: String, on store: SharedStore, now: Date) {
        guard let local else { return }
        switch status.phase {
        case .idle:
            localIsBusy = true
            status.phase = .recording
            store.log(.keyboard, "lab: tap record, mode \(mode)")
            local.start(mode: mode, onLevels: { [weak self] in self?.levels = $0 }) { [weak self] problem in
                guard let self else { return }
                store.log(.keyboard, "lab: recording failed (\(problem))")
                self.local?.cancel()
                self.localIsBusy = false
                self.status.phase = .idle
                self.levels = AudioLevels()
                self.notice = "The microphone could not start (\(problem)). Check that BetterWisper may use the microphone, then try again."
            }
        case .recording:
            store.log(.keyboard, "lab: tap stop")
            status.phase = .transcribing
            stoppedAt = now
            levels = AudioLevels()
            local.finish { [weak self] text, problem in
                guard let self else { return }
                self.localIsBusy = false
                self.status.phase = .idle
                self.stoppedAt = nil
                if let text, !text.isEmpty {
                    self.insertText(text)
                    // The app shows the last dictation, to be copied when it did not land where it was meant to.
                    store.status = DictationStatus(phase: .idle, lastResult: DictationResult(text: text, createdAt: Date(), isForKeyboard: false))
                    self.corrected = nil
                    self.undoable = nil
                    self.typed = nil
                    self.settledFor = nil
                } else {
                    self.notice = problem ?? "No speech was recognized."
                }
            }
        case .transcribing:
            break
        }
    }

    private func refresh() {
        guard let store else { return }
        if store.recordsKeyStrokes != (recorder != nil) { recorder = recorder == nil ? StrokeRecorder(store: store) : nil }
        // A keyboard that records by itself has its own state. What the app says is about the app.
        guard !recordsByItself else { return }
        let now = Date()
        // Only what is different is announced: the bar draws itself again each time.
        let latest = store.status
        if status != latest { status = latest }
        pollLevels(status.phase == .recording)
        if let since = presumedDeadSince, let heartbeat = store.heartbeat, heartbeat > since {
            // It was only stalled. What it says counts again.
            store.log(.keyboard, "the app is answering again")
            presumedDeadSince = nil
            notice = nil
        }
        let listening = store.isAppListening(now: now) && presumedDeadSince == nil
        if isAppListening != listening { isAppListening = listening }
        if status.phase == .transcribing, stoppedAt == nil { stoppedAt = now }
        if status.phase != .transcribing, pending?.command.kind != .stop, stoppedAt != nil { stoppedAt = nil }
        if isAppListening, isOpeningApp { isOpeningApp = false }
        followUp(on: store, now: now)
        // Something is under way that also moves on with the time, not only with news from the app.
        poll?.isBusy = pending != nil || presumedDeadSince != nil || status.phase != .idle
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
            corrected = nil
            undoable = nil
            typed = nil
            settledFor = nil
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
