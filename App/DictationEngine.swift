import AVFoundation
import Foundation
import UIKit
import WisperCore

/// Gets the speech model onto the iPhone for the keyboard, and records the dictations made in the app itself.
/// The keyboard records and transcribes its own: there is no session, and nothing here waits for the keyboard.
@MainActor
final class DictationEngine: ObservableObject {
    enum State: Equatable {
        case idle
        case recording
        case transcribing
    }

    enum ModelState: Equatable {
        case notLoaded
        case downloading(Double)
        case ready
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var modelState: ModelState = .notLoaded
    @Published private(set) var lastText = ""
    @Published private(set) var errorMessage: String?
    @Published private(set) var levels = AudioLevels()
    /// Facts about the last dictation, for reporting a problem.
    @Published private(set) var lastDiagnostics = ""

    /// True once the model is on this iPhone, so later launches load it without asking.
    static var modelWasDownloaded: Bool { Transcriber.isDownloaded(in: .appGroup) }

    private static let minimumSamples = Int(AudioCapture.sampleRate * 0.3)
    private static let silencePeak: Float = 0.01

    private let store = SharedStore.appGroup
    private let capture = AudioCapture()
    private let transcriber = Transcriber()
    private let meter = LevelMeter()
    private var audioObservers: [NSObjectProtocol] = []
    private var lastResult: DictationResult?
    private var isStarting = false

    init() {
        // The last dictation outlives the app being closed, so that it can still be copied.
        lastResult = store.status.lastResult
        lastText = lastResult?.text ?? ""
        #if DEBUG
        // The keyboard hears the same recording as the app in end-to-end tests.
        if let file = ProcessInfo.processInfo.environment["BW_TEST_AUDIO_FILE"] { store.testAudioFile = file }
        #endif
        let center = NotificationCenter.default
        audioObservers = [
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
                let began = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
                MainActor.assumeIsolated { if began { self?.cancelRecording(because: "audio interrupted") } }
            },
            center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.cancelRecording(because: "media services reset") }
            },
        ]
        capture.onConfigurationChange = { [weak self] in
            MainActor.assumeIsolated { self?.recoverFromRouteChange() }
        }
        capture.onTrouble = { [store] note in store.log(.app, note) }
        capture.onLevel = { [meter] rms in
            let levels = meter.append(rms: rms)
            Task { @MainActor [weak self] in self?.levels = levels }
        }
        store.trimLog()
        store.log(.app, "launch")
        // Left by builds that kept a session: no keyboard waits for an answer any more.
        store.heartbeat = nil
        store.command = nil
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
            store.log(.app, "model ready after \(String(format: "%.1f", Date().timeIntervalSince(began))) s")
        } catch {
            modelState = .failed(error.localizedDescription)
            store.log(.app, "model failed: \(error.localizedDescription)")
        }
    }

    /// Records in the app itself, to try dictation where the result can be seen.
    func startRecording() async {
        guard state == .idle, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        do {
            // Starting audio I/O can block for seconds, so it stays off the main thread.
            try await Task.detached { [capture] in try capture.startEngine() }.value
        } catch {
            fail(error)
            return
        }
        errorMessage = nil
        meter.reset()
        levels = AudioLevels()
        capture.begin()
        state = .recording
        store.log(.app, "recording in the app")
        publish()
    }

    func stopRecording() {
        guard state == .recording else { return }
        let samples = capture.end()
        capture.stopEngine()
        state = .transcribing
        store.log(.app, "stopped with \(samples.count) samples")
        publish()
        Task { await finish(samples) }
    }

    private func cancelRecording(because reason: String) {
        guard state == .recording else { return }
        _ = capture.end()
        capture.stopEngine()
        state = .idle
        store.log(.app, "recording dropped: \(reason)")
        publish()
    }

    private func finish(_ samples: [Float]) async {
        defer {
            state = .idle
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
            lastResult = DictationResult(text: text, createdAt: Date(), isForKeyboard: false)
            store.log(.app, "result \(text.count) characters, kept in the app: \(detail)")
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

    /// iOS stops the engine when the audio route changes. Restart it for the recording under way.
    private func recoverFromRouteChange() {
        guard state == .recording else { return }
        do {
            try capture.restartEngine()
            store.log(.app, "audio route changed, engine restarted")
        } catch {
            store.log(.app, "audio route changed, restart failed: \(error.localizedDescription)")
            errorMessage = "The microphone changed. Try again."
            cancelRecording(because: "route change")
        }
    }

    private func fail(_ error: Error) {
        errorMessage = error.localizedDescription
        let reason = (error as? LocalizedError)?.failureReason.map { " (\($0))" } ?? ""
        store.log(.app, "error: \(error.localizedDescription)\(reason)")
        publish()
    }

    /// The keyboard dictates by itself and leaves its last dictation in the shared store.
    func takeLastFromKeyboard() {
        guard let stored = store.status.lastResult, stored.createdAt > (lastResult?.createdAt ?? .distantPast) else { return }
        lastResult = stored
        lastText = stored.text
    }

    /// Keeps the last dictation where the next launch finds it.
    private func publish() {
        takeLastFromKeyboard()
        store.status = DictationStatus(phase: .idle, lastResult: lastResult, errorMessage: nil, acknowledgedCommandID: nil, modelIsLoading: nil)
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
