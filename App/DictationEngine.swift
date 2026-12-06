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

    /// How long the microphone stays on after the last dictation.
    static let warmDuration: TimeInterval = 10 * 60
    private static let minimumSamples = Int(AudioCapture.sampleRate * 0.3)
    private static let maximumPreviewSamples = Int(AudioCapture.sampleRate * 30)

    private let store = SharedStore.appGroup
    private let capture = AudioCapture()
    private let transcriber = Transcriber()
    private var commandObserver: DarwinNotifier?
    private var interruptionObserver: NSObjectProtocol?
    private var heartbeat: Timer?
    private var previewTask: Task<Void, Never>?
    private var lastResult: DictationResult?
    private var handledCommandID: UUID?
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
        } catch {
            modelState = .failed(error.localizedDescription)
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
        partialText = ""
        publish()
    }

    func startRecording() {
        guard state == .warm else { return }
        guard modelState == .ready else {
            errorMessage = "The speech model is still loading."
            publish()
            return
        }
        errorMessage = nil
        partialText = ""
        capture.begin()
        state = .recording
        publish()
        previewTask = Task { [weak self] in await self?.runPreviewLoop() }
    }

    func stopRecording() {
        guard state == .recording else { return }
        let samples = capture.end()
        previewTask?.cancel()
        state = .transcribing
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
        guard samples.count >= Self.minimumSamples else { return }
        do {
            let text = FillerCleaner.clean(try await transcriber.transcribe(samples, mode: store.languageMode))
            lastText = text
            lastResult = DictationResult(text: text, createdAt: Date())
        } catch {
            errorMessage = error.localizedDescription
        }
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

    private func handleCommand() {
        guard let command = store.command, command.id != handledCommandID else { return }
        handledCommandID = command.id
        guard command.isFresh(now: Date()) else { return }
        switch command.kind {
        case .start: startRecording()
        case .stop: stopRecording()
        case .cancel: cancelRecording()
        }
    }

    private func beat() {
        if state == .warm, Date() > sleepDeadline {
            sleep()
        } else {
            publish()
        }
    }

    private func extendWarmTime() {
        sleepDeadline = Date().addingTimeInterval(Self.warmDuration)
    }

    private func fail(_ error: Error) {
        errorMessage = error.localizedDescription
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
            heartbeat: state == .asleep ? .distantPast : Date()
        )
        DarwinNotifier.post(SharedConfig.statusNotification)
    }
}
