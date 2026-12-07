import AVFoundation
import Foundation
import UIKit
import WisperCore

/// Owns the recording session and serves the keyboard's commands.
@MainActor
final class DictationEngine: ObservableObject {
    enum State: Equatable {
        /// Microphone off. The keyboard has to open the app to wake it.
        case asleep
        /// Microphone engine running so the keyboard can start recording from any app.
        case warm
        case recording
        case transcribing
    }

    enum ModelState: Equatable {
        case notLoaded
        case downloading(Double)
        case ready
        case failed(String)
    }

    @Published private(set) var state: State = .asleep
    @Published private(set) var modelState: ModelState = .notLoaded
    @Published private(set) var partialText = ""
    @Published private(set) var lastText = ""
    @Published private(set) var errorMessage: String?
    @Published private(set) var levels = AudioLevels()
    /// Facts about the last dictation, for reporting a problem.
    @Published private(set) var lastDiagnostics = ""

    private static let modelDownloadedKey = "modelDownloaded"
    /// True once the model has been downloaded on this iPhone, so later launches load it without asking.
    static var modelWasDownloaded: Bool { UserDefaults.standard.bool(forKey: modelDownloadedKey) }

    /// How long the microphone stays on after the last dictation.
    /// The length of a minute. End-to-end tests shorten it with `BW_TEST_MINUTE_SECONDS`.
    static let minute: TimeInterval = {
        #if DEBUG
        if let seconds = ProcessInfo.processInfo.environment["BW_TEST_MINUTE_SECONDS"].flatMap(Double.init) { return seconds }
        #endif
        return 60
    }()
    private static let minimumSamples = Int(AudioCapture.sampleRate * 0.3)
    private static let silencePeak: Float = 0.01
    private static let maximumPreviewSamples = Int(AudioCapture.sampleRate * 30)

    private let store = SharedStore.appGroup
    private let capture = AudioCapture()
    private let transcriber = Transcriber()
    private let meter = LevelMeter()
    private let liveActivity = SessionActivityController()
    /// Whether iOS is showing the session on the Lock Screen and in the Dynamic Island.
    @Published private(set) var liveActivityIsShown = false
    private var commandObserver: DarwinNotifier?
    private var housekeeping: Timer?
    private var audioObservers: [NSObjectProtocol] = []
    private var previewTask: Task<Void, Never>?
    private var lastResult: DictationResult?
    private var acknowledgedCommandID: UUID?
    private var recordingBegan: Date?
    /// Whether a keyboard asked for the recording in progress, by starting it or by stopping it.
    /// Only then does a keyboard type the result; one made in Try it stays in the app.
    private var recordingIsForKeyboard = false
    /// When the session was last turned on or dictated into. The setting counts from here.
    @Published private(set) var lastUse = Date.distantPast
    /// When the session turns itself off; nil while it is off or set to stay on.
    var sessionEnd: Date? {
        state == .asleep ? nil : store.keepAlive.sessionEnd(after: lastUse, minute: Self.minute)
    }
    private var isWaking = false
    private var wasInterrupted = false

    init() {
        // The last dictation outlives the app being closed, so that it can still be copied.
        lastResult = store.status.lastResult
        lastText = lastResult?.text ?? ""
        Self.current = self
        SessionStopper.stop = { [weak self] in self?.sleep(because: "turned off from the Live Activity") }
        commandObserver = DarwinNotifier(name: SharedConfig.commandNotification) { [weak self] in
            MainActor.assumeIsolated { self?.handleCommand() }
        }
        let center = NotificationCenter.default
        audioObservers = [
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
                let began = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
                MainActor.assumeIsolated {
                    if began {
                        guard self?.state != .asleep else { return }
                        self?.sleep(because: "audio interrupted")
                        self?.wasInterrupted = true
                    } else {
                        self?.resumeAfterInterruption()
                    }
                }
            },
            center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.sleep(because: "media services reset") }
            },
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: capture.engineForNotifications, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.recoverFromRouteChange() }
            },
        ]
        capture.onAudioTick = { [store] in store.heartbeat = Date() }
        capture.onTrouble = { [store] note in store.log(.app, note) }
        capture.onLevel = { [store, meter] rms in
            let levels = meter.append(rms: rms)
            store.levels = levels
            Task { @MainActor [weak self] in self?.levels = levels }
        }
        store.trimLog()
        store.log(.app, "launch")
        publish()
    }

    private var isModelLoading: Bool {
        if case .downloading = modelState { return true }
        return false
    }

    func loadModel() async {
        switch modelState {
        case .downloading, .ready: return
        case .notLoaded, .failed: break
        }
        modelState = .downloading(0)
        publish()
        // The user may leave for another app while this runs. Ask iOS for time to finish; if it
        // suspends the app anyway, loading carries on when the app runs again.
        var background = UIBackgroundTaskIdentifier.invalid
        background = UIApplication.shared.beginBackgroundTask(withName: "Load speech model") { [store] in
            store.log(.app, "iOS is pausing the app before the model finished loading")
            UIApplication.shared.endBackgroundTask(background)
            background = .invalid
        }
        defer {
            if background != .invalid { UIApplication.shared.endBackgroundTask(background) }
            publish()
        }
        let began = Date()
        do {
            #if DEBUG
            // The end-to-end tests make loading slow on purpose, to see what the user sees meanwhile.
            if let seconds = ProcessInfo.processInfo.environment["BW_TEST_MODEL_DELAY"].flatMap(Double.init) {
                try await Task.sleep(for: .seconds(seconds))
            }
            #endif
            try await transcriber.prepare { [weak self] fraction in
                Task { @MainActor in
                    guard let self, case .downloading = self.modelState else { return }
                    self.modelState = .downloading(fraction)
                }
            }
            modelState = .ready
            UserDefaults.standard.set(true, forKey: Self.modelDownloadedKey)
            store.log(.app, "model ready after \(String(format: "%.1f", Date().timeIntervalSince(began))) s")
        } catch {
            modelState = .failed(error.localizedDescription)
            store.log(.app, "model failed: \(error.localizedDescription)")
        }
    }

    /// Turns the microphone engine on. Only works while the app is in the foreground.
    func wake() async {
        guard state == .asleep, !isWaking else {
            extendWarmTime()
            return
        }
        isWaking = true
        defer { isWaking = false }
        do {
            // Starting audio I/O can block for seconds, so it stays off the main thread.
            try await Task.detached { [capture] in try capture.startEngine() }.value
        } catch {
            fail(error)
            return
        }
        errorMessage = nil
        state = .warm
        store.log(.app, "session on")
        extendWarmTime()
        store.heartbeat = Date()
        housekeeping = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.keepHouse() }
        }
        publish()
    }

    /// The engine of the running app, for the shortcut, which iOS runs outside any view.
    private(set) static weak var current: DictationEngine?

    /// The shortcut or its link brought the app to the front to turn the session on.
    func turnOnFromShortcut() async {
        store.log(.app, "shortcut: turn the session on")
        await wake()
        publish()
    }

    /// The keyboard opened the app because its start command went unanswered.
    func startFromKeyboard() async {
        await wake()
        // That command is being served now. Answering it again a second later would start a second recording.
        if let command = store.command, command.kind == .start { acknowledgedCommandID = command.id }
        startRecording(forKeyboard: true)
        publish()
    }

    /// A call, Siri or another recording app took the microphone. When it gives it back, turn the
    /// session on again, so the next tap on the keyboard does not have to open the app.
    /// iOS may refuse this in the background; then the session stays off and the keyboard opens the app as before.
    private func resumeAfterInterruption() {
        guard wasInterrupted, state == .asleep else { return }
        wasInterrupted = false
        store.log(.app, "interruption ended, turning the session back on")
        Task {
            await wake()
            if state == .asleep { store.log(.app, "could not turn the session back on after the interruption") }
        }
    }

    func sleep(because reason: String = "turned off") {
        guard state != .asleep else { return }
        previewTask?.cancel()
        housekeeping?.invalidate()
        housekeeping = nil
        capture.stopEngine()
        store.heartbeat = nil
        state = .asleep
        store.log(.app, "session off: \(reason)")
        partialText = ""
        publish()
    }

    func startRecording(forKeyboard: Bool) {
        guard state == .warm else {
            store.log(.app, "start ignored in state \(state)")
            return
        }
        recordingIsForKeyboard = forKeyboard
        // Recording does not need the model. After a cold start the model can take a while to load,
        // and the user is already talking: record now, transcribe once the model is there.
        if modelState != .ready {
            guard Self.modelWasDownloaded else {
                errorMessage = "Open BetterWisper and download the speech model first."
                store.log(.app, "start refused: model \(modelState)")
                publish()
                return
            }
            store.log(.app, "recording while the model loads (\(modelState))")
            Task { await loadModel() }
        }
        errorMessage = nil
        partialText = ""
        meter.reset()
        levels = AudioLevels()
        capture.begin()
        recordingBegan = Date()
        state = .recording
        store.log(.app, "recording")
        publish()
        previewTask = Task { [weak self] in await self?.runPreviewLoop() }
    }

    func stopRecording() {
        guard state == .recording else {
            store.log(.app, "stop ignored in state \(state)")
            return
        }
        let samples = capture.end()
        previewTask?.cancel()
        state = .transcribing
        store.log(.app, "stopped with \(samples.count) samples")
        publish()
        let forKeyboard = recordingIsForKeyboard
        Task { await finish(samples, forKeyboard: forKeyboard) }
    }

    func cancelRecording() {
        guard state == .recording else { return }
        _ = capture.end()
        previewTask?.cancel()
        partialText = ""
        state = .warm
        publish()
    }

    private func finish(_ samples: [Float], forKeyboard: Bool) async {
        defer {
            partialText = ""
            if state == .transcribing { state = .warm }
            extendWarmTime()
            publish()
        }
        let seconds = Double(samples.count) / AudioCapture.sampleRate
        let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
        let audio = String(format: "%.1f s of audio, peak level %.3f", seconds, peak)
        guard samples.count >= Self.minimumSamples else {
            report("No audio reached BetterWisper.", detail: audio)
            return
        }
        guard peak >= Self.silencePeak else {
            report("The microphone delivered silence.", detail: audio)
            return
        }
        guard await modelBecomesReady() else {
            report("The speech model could not be loaded. Open BetterWisper to try again.", detail: audio)
            return
        }
        do {
            let started = Date()
            let outcome = try await transcriber.transcribe(samples, known: knownLanguages)
            let text = FillerCleaner.clean(outcome.text)
            if !text.isEmpty, outcome.languageIsTrusted, let language = outcome.language, !store.spokenLanguages.contains(language) {
                // Next time this language gets the right pass first.
                store.spokenLanguages.insert(language)
                store.log(.app, "now known to speak \(language)")
            }
            let detail = String(format: "%@, transcribed in %.1f s", audio, Date().timeIntervalSince(started))
            guard !text.isEmpty else {
                report("No speech was recognized.", detail: detail)
                return
            }
            lastDiagnostics = detail
            lastText = text
            lastResult = DictationResult(text: text, createdAt: Date(), isForKeyboard: forKeyboard)
            store.log(.app, "result \(text.count) characters\(forKeyboard ? "" : ", kept in the app"): \(detail)")
        } catch {
            report(error.localizedDescription, detail: audio)
        }
    }

    /// Waits for a model that is still loading. False when it cannot be loaded.
    private func modelBecomesReady() async -> Bool {
        if modelState != .ready {
            store.log(.app, "waiting for the model (\(modelState))")
            await loadModel()
        }
        while case .downloading = modelState {
            try? await Task.sleep(for: .milliseconds(200))
        }
        return modelState == .ready
    }

    /// A dictation that yields no text always says why, in the app and on the keyboard.
    private func report(_ message: String, detail: String) {
        errorMessage = message
        lastDiagnostics = detail
        store.log(.app, "no text: \(message) \(detail)")
    }

    /// The languages of the phone and those dictated before.
    private var knownLanguages: Set<String> {
        #if DEBUG
        if let override = ProcessInfo.processInfo.environment["BW_TEST_KNOWN_LANGUAGES"] {
            return Set(override.split(separator: ",").map(String.init))
        }
        #endif
        return LanguageRules.codes(fromPreferredLanguages: Locale.preferredLanguages).union(store.spokenLanguages)
    }

    /// Re-transcribes the audio so far, as fast as the model allows, for the live preview.
    private func runPreviewLoop() async {
        while !Task.isCancelled, state == .recording {
            try? await Task.sleep(for: .milliseconds(700))
            let samples = capture.snapshot()
            guard samples.count >= Self.minimumSamples, samples.count <= Self.maximumPreviewSamples else { continue }
            guard let text = try? await transcriber.transcribe(samples, known: knownLanguages).text else { continue }
            guard !Task.isCancelled, state == .recording else { return }
            partialText = FillerCleaner.clean(text)
            publish()
        }
    }

    /// Runs on the keyboard's signal and again every second, so a dropped signal only costs a second.
    private func handleCommand() {
        guard let command = store.command, command.id != acknowledgedCommandID else { return }
        // Only a start can go stale: a recording must not begin long after the tap. A stop or cancel
        // the user asked for is still what they want when the app gets to it late.
        guard command.kind != .start || command.isFresh(now: Date()) else {
            acknowledgedCommandID = command.id
            store.log(.app, "command \(command.kind.rawValue) too old, ignored")
            return
        }
        // With the session off the microphone cannot start from the background. Leaving the
        // command unanswered makes the keyboard open the app, which is the only way to start.
        guard state != .asleep else {
            store.log(.app, "command \(command.kind.rawValue) while session off, left for the keyboard to open the app")
            return
        }
        // A stop or cancel ends the recording it was sent for. One left over from an earlier dictation
        // must not end a recording that began after it.
        if command.kind != .start, state == .recording, let recordingBegan, command.issuedAt < recordingBegan {
            acknowledgedCommandID = command.id
            store.log(.app, "command \(command.kind.rawValue) is older than this recording, ignored")
            return
        }
        acknowledgedCommandID = command.id
        store.log(.app, "command \(command.kind.rawValue)")
        switch command.kind {
        case .start: startRecording(forKeyboard: true)
        case .stop:
            // A recording begun in Try it and ended from a keyboard is wanted where that keyboard is.
            recordingIsForKeyboard = true
            stopRecording()
        case .cancel: cancelRecording()
        }
        publish()
    }

    private func keepHouse() {
        // Read each time, so that a change of the setting counts for the session that is already on.
        if state == .warm, let end = sessionEnd, Date() > end {
            sleep(because: "not used for \(store.keepAlive.title)")
        } else {
            handleCommand()
        }
        // Also after a change of the setting, which moves the time the session ends.
        syncLiveActivity()
    }

    /// iOS stops the engine when the audio route changes. Restart it on the same session.
    private func recoverFromRouteChange() {
        guard state != .asleep else { return }
        do {
            try capture.restartEngine()
            store.log(.app, "audio route changed, engine restarted")
        } catch {
            store.log(.app, "audio route changed, restart failed: \(error.localizedDescription)")
            errorMessage = "The microphone changed. Open BetterWisper to turn dictation back on."
            sleep(because: "route change")
        }
    }

    private func extendWarmTime() {
        lastUse = Date()
    }

    private func fail(_ error: Error) {
        errorMessage = error.localizedDescription
        let reason = (error as? LocalizedError)?.failureReason.map { " (\($0))" } ?? ""
        store.log(.app, "error: \(error.localizedDescription)\(reason)")
        publish()
    }

    /// The Live Activity follows the session: on, when it ends, recording or not.
    private func syncLiveActivity() {
        liveActivity.sync(isOn: state != .asleep, endsAt: sessionEnd, isRecording: state == .recording)
        if liveActivityIsShown != liveActivity.isShown { liveActivityIsShown = liveActivity.isShown }
    }

    private func publish() {
        syncLiveActivity()
        let phase: DictationPhase
        switch state {
        case .asleep, .warm: phase = .idle
        case .recording: phase = .recording
        case .transcribing: phase = .transcribing
        }
        store.status = DictationStatus(
            phase: phase,
            partialText: partialText,
            lastResult: lastResult,
            errorMessage: errorMessage,
            acknowledgedCommandID: acknowledgedCommandID,
            modelIsLoading: isModelLoading ? true : nil
        )
        DarwinNotifier.post(SharedConfig.statusNotification)
    }
}

/// Rolling loudness window, filled from the audio thread.
private final class LevelMeter: @unchecked Sendable {
    private let lock = NSLock()
    private var levels = AudioLevels()

    func append(rms: Float) -> AudioLevels {
        lock.withLock {
            levels.append(rms: rms, now: Date())
            return levels
        }
    }

    func reset() {
        lock.withLock { levels = AudioLevels() }
    }
}
