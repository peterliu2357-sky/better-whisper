import AVFoundation
import Foundation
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
    /// Facts about the last dictation, for reporting a problem.
    @Published private(set) var lastDiagnostics = ""

    /// How long the microphone stays on after the last dictation.
    static let warmDuration: TimeInterval = 10 * 60
    private static let minimumSamples = Int(AudioCapture.sampleRate * 0.3)
    private static let silencePeak: Float = 0.003
    private static let maximumPreviewSamples = Int(AudioCapture.sampleRate * 30)

    private let store = SharedStore.appGroup
    private let capture = AudioCapture()
    private let transcriber = Transcriber()
    private var commandObserver: DarwinNotifier?
    private var interruptionObserver: NSObjectProtocol?
    private var heartbeat: Timer?
    private var previewTask: Task<Void, Never>?
    private var lastResult: DictationResult?
    private var acknowledgedCommandID: UUID?
    private var sleepDeadline = Date.distantPast
    private var isWaking = false

    init() {
        commandObserver = DarwinNotifier(name: SharedConfig.commandNotification) { [weak self] in
            MainActor.assumeIsolated { self?.handleCommand() }
        }
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let began = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
            guard began else { return }
            MainActor.assumeIsolated { self?.sleep() }
        }
        store.trimLog()
        store.log(.app, "launch")
        publish()
    }

    func loadModel() async {
        switch modelState {
        case .downloading, .ready: return
        case .notLoaded, .failed: break
        }
        modelState = .downloading(0)
        do {
            try await transcriber.prepare { [weak self] fraction in
                Task { @MainActor in
                    guard let self, case .downloading = self.modelState else { return }
                    self.modelState = .downloading(fraction)
                }
            }
            modelState = .ready
            store.log(.app, "model ready")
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
        heartbeat = Timer.scheduledTimer(withTimeInterval: DictationStatus.heartbeatInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.beat() }
        }
        publish()
    }

    func sleep() {
        guard state != .asleep else { return }
        previewTask?.cancel()
        heartbeat?.invalidate()
        heartbeat = nil
        capture.stopEngine()
        state = .asleep
        store.log(.app, "session off")
        partialText = ""
        publish()
    }

    func startRecording() {
        guard state == .warm else {
            store.log(.app, "start ignored in state \(state)")
            return
        }
        guard modelState == .ready else {
            errorMessage = "The speech model is still loading."
            store.log(.app, "start refused: model \(modelState)")
            publish()
            return
        }
        errorMessage = nil
        partialText = ""
        capture.begin()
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
        Task { await finish(samples) }
    }

    func cancelRecording() {
        guard state == .recording else { return }
        _ = capture.end()
        previewTask?.cancel()
        partialText = ""
        state = .warm
        publish()
    }

    private func finish(_ samples: [Float]) async {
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
        do {
            let started = Date()
            let raw = try await transcriber.transcribe(samples, mode: store.languageMode)
            let text = FillerCleaner.clean(raw)
            let detail = String(format: "%@, transcribed in %.1f s", audio, Date().timeIntervalSince(started))
            guard !text.isEmpty else {
                report("No speech was recognized.", detail: detail)
                return
            }
            lastDiagnostics = detail
            lastText = text
            lastResult = DictationResult(text: text, createdAt: Date())
            store.log(.app, "result \(text.count) characters: \(detail)")
        } catch {
            report(error.localizedDescription, detail: audio)
        }
    }

    /// A dictation that yields no text always says why, in the app and on the keyboard.
    private func report(_ message: String, detail: String) {
        errorMessage = message
        lastDiagnostics = detail
        store.log(.app, "no text: \(message) \(detail)")
    }

    /// Re-transcribes the audio so far, as fast as the model allows, for the live preview.
    private func runPreviewLoop() async {
        while !Task.isCancelled, state == .recording {
            try? await Task.sleep(for: .milliseconds(700))
            let samples = capture.snapshot()
            guard samples.count >= Self.minimumSamples, samples.count <= Self.maximumPreviewSamples else { continue }
            guard let text = try? await transcriber.transcribe(samples, mode: store.languageMode) else { continue }
            guard !Task.isCancelled, state == .recording else { return }
            partialText = FillerCleaner.clean(text)
            publish()
        }
    }

    /// Runs on the keyboard's signal and again on every heartbeat, so a dropped signal only costs a second.
    private func handleCommand() {
        guard let command = store.command, command.id != acknowledgedCommandID else { return }
        acknowledgedCommandID = command.id
        guard command.isFresh(now: Date()) else {
            store.log(.app, "command \(command.kind.rawValue) too old, ignored")
            publish()
            return
        }
        store.log(.app, "command \(command.kind.rawValue)")
        switch command.kind {
        case .start: startRecording()
        case .stop: stopRecording()
        case .cancel: cancelRecording()
        }
        publish()
    }

    private func beat() {
        if state == .warm, Date() > sleepDeadline {
            sleep()
        } else {
            handleCommand()
            publish()
        }
    }

    private func extendWarmTime() {
        sleepDeadline = Date().addingTimeInterval(Self.warmDuration)
    }

    private func fail(_ error: Error) {
        errorMessage = error.localizedDescription
        store.log(.app, "error: \(error.localizedDescription)")
        publish()
    }

    private func publish() {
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
            heartbeat: state == .asleep ? .distantPast : Date(),
            acknowledgedCommandID: acknowledgedCommandID
        )
        DarwinNotifier.post(SharedConfig.statusNotification)
    }
}
