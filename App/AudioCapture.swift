import AVFoundation
import WisperCore

/// Keeps the microphone engine running and collects 16 kHz mono samples between `begin` and `end`.
final class AudioCapture: @unchecked Sendable {
    static let sampleRate: Double = 16_000

    /// A new one for every start. An engine keeps the hardware format it first saw, and one made
    /// before another app changed the route or the sample rate can refuse to start on the new one.
    private var engine = AVAudioEngine()
    private var configurationObserver: NSObjectProtocol?
    private let lock = NSLock()
    private var samples: [Float] = []
    private var isCollecting = false
    private var lastTick = Date.distantPast

    init() {
        #if DEBUG
        // Read at launch, so that a test's choice of recording holds from the first moment.
        _ = Self.testSamples
        #endif
        configurationObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] note in
            // Only the engine in use counts: one that was replaced may still say goodbye.
            guard let self, (note.object as AnyObject?) === self.currentEngine else { return }
            self.onConfigurationChange?()
        }
    }

    deinit {
        if let configurationObserver { NotificationCenter.default.removeObserver(configurationObserver) }
    }

    private var currentEngine: AVAudioEngine { lock.withLock { engine } }

    /// Called on the main thread when iOS stopped the engine because the route or its format changed.
    var onConfigurationChange: (() -> Void)?

    /// Called from the audio thread about twice a second while the engine delivers audio.
    /// It is the proof that the session is alive: a background app's main thread is throttled.
    var onAudioTick: (@Sendable () -> Void)?
    /// Called from the audio thread with the loudness (RMS) of each buffer while collecting.
    var onLevel: (@Sendable (Float) -> Void)?

    /// Called with what went wrong when the microphone was not ready, for the diagnostics log.
    var onTrouble: (@Sendable (String) -> Void)?
    /// One at a time: turning the session on runs off the main thread, a restart after a route change on it.
    private let engineLock = NSLock()

    /// Starts the microphone. iOS only allows this while the app is in the foreground.
    func startEngine() throws {
        try engineLock.withLock {
            guard !engine.isRunning else { return }
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: Self.sessionOptions)
            try session.setActive(true)
            // Activating the session makes iOS reconfigure audio, and for that moment the microphone
            // can refuse a tap. It is ready a moment later.
            var attempt = 1
            while true {
                do {
                    try installTapAndStart()
                    return
                } catch let error as CaptureError where error.isWorthRetrying && attempt < Self.startAttempts {
                    onTrouble?("microphone not ready (attempt \(attempt)): \(error.failureReason ?? "") [\(Self.describe(session))]")
                    attempt += 1
                    Thread.sleep(forTimeInterval: 0.3)
                } catch {
                    onTrouble?("microphone did not start: \((error as? CaptureError)?.failureReason ?? "\(error)") [\(Self.describe(session))]")
                    try? session.setActive(false, options: .notifyOthersOnDeactivation)
                    throw error
                }
            }
        }
    }
    private static let startAttempts = 3

    /// Turning the session on must not change what the user hears from another app.
    /// - `mixWithOthers`: their music keeps playing.
    /// - `defaultToSpeaker`: on the phone itself it stays on the speaker instead of the earpiece.
    /// - `allowBluetoothA2DP`, `allowAirPlay`: it stays on their headphones or AirPlay speaker, in full quality.
    /// Not `allowBluetoothHFP`: the hands-free profile is what gives a headset's microphone, and it plays
    /// music in telephone quality for as long as the session is on. With Bluetooth headphones the
    /// phone's own microphone listens instead.
    static let sessionOptions: AVAudioSession.CategoryOptions = [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP, .allowAirPlay]

    /// The route and rates at the moment of trouble, for the diagnostics log. Kinds of ports only:
    /// their names can be a person's.
    private static func describe(_ session: AVAudioSession) -> String {
        let route = session.currentRoute
        let inputs = route.inputs.map(\.portType.rawValue).joined(separator: "+")
        let outputs = route.outputs.map(\.portType.rawValue).joined(separator: "+")
        return "in \(inputs) out \(outputs) rate \(Int(session.sampleRate)) other audio \(session.isOtherAudioPlaying)"
    }

    /// Lets go of the engine in use and makes the next one.
    private func replaceEngine() {
        let old = engine
        try? BWExceptionCatcher.perform {
            old.inputNode.removeTap(onBus: 0)
            old.stop()
        }
        let new = AVAudioEngine()
        lock.withLock { engine = new }
    }

    /// Brings the engine back after iOS stopped it for a route change, such as headphones connecting.
    /// The session stays as it is: reconfiguring it from the background fails.
    func restartEngine() throws {
        try engineLock.withLock {
            try installTapAndStart()
        }
    }

    /// AVAudioEngine answers a microphone that is changing under it (no input for a moment, another
    /// sample rate than a moment ago, a tap still there) with an Objective-C exception. None of them
    /// may end the app, so everything that can raise one runs where it is caught.
    private func installTapAndStart() throws {
        guard let outputFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Self.sampleRate, channels: 1, interleaved: false) else {
            throw CaptureError.unsupportedInputFormat
        }
        let conversion = Conversion(to: outputFormat)
        var hasInput = false
        var startError: Error?
        replaceEngine()
        let engine = engine
        do {
            try BWExceptionCatcher.perform {
                let input = engine.inputNode
                let inputFormat = input.outputFormat(forBus: 0)
                guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else { return }
                hasInput = true
                input.removeTap(onBus: 0)
                #if DEBUG
                Self.raiseTestTapFault()
                #endif
                // No format given: the tap takes the microphone's format as it is at this very moment.
                // One read a moment earlier may no longer be it, and a tap asked for another format raises.
                input.installTap(onBus: 0, bufferSize: 4096, format: nil) { [weak self] buffer, _ in
                    self?.tick()
                    self?.append(buffer, conversion: conversion)
                }
                engine.prepare()
                do {
                    #if DEBUG
                    try Self.throwTestStartFault()
                    #endif
                    try engine.start()
                } catch { startError = error }
            }
        } catch {
            throw CaptureError.microphoneNotReady(error.localizedDescription)
        }
        guard hasInput else { throw CaptureError.microphoneNotReady("the microphone has no format yet") }
        if let startError {
            try? BWExceptionCatcher.perform { engine.inputNode.removeTap(onBus: 0) }
            let error = startError as NSError
            throw CaptureError.engineDidNotStart("\(error.domain) \(error.code)")
        }
    }

    /// Turns what the microphone delivers into 16 kHz mono. The microphone's format is only known
    /// for sure from the buffers themselves, and can change when the route does.
    private final class Conversion: @unchecked Sendable {
        let outputFormat: AVAudioFormat
        private var converter: AVAudioConverter?
        private var inputFormat: AVAudioFormat?

        init(to outputFormat: AVAudioFormat) { self.outputFormat = outputFormat }

        /// Only called from the audio thread.
        func converter(from format: AVAudioFormat) -> AVAudioConverter? {
            if converter == nil || inputFormat != format {
                converter = AVAudioConverter(from: format, to: outputFormat)
                inputFormat = format
            }
            return converter
        }
    }

    private func tick() {
        let now = Date()
        let due = lock.withLock {
            guard now.timeIntervalSince(lastTick) >= Liveness.writeInterval else { return false }
            lastTick = now
            return true
        }
        if due { onAudioTick?() }
    }

    func stopEngine() {
        engineLock.withLock {
            try? BWExceptionCatcher.perform {
                engine.inputNode.removeTap(onBus: 0)
                engine.stop()
            }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        _ = end()
    }

    func begin() {
        lock.withLock {
            samples.removeAll(keepingCapacity: true)
            isCollecting = true
            #if DEBUG
            testCursor = 0
            #endif
        }
    }

    #if DEBUG
    /// On an iPhone, AVAudioEngine raises an Objective-C exception from installTap when the microphone's
    /// format changes under it, as it does while iOS reconfigures audio. The simulator never does, so
    /// tests ask for it: `BW_TEST_TAP_FAULTS` is how many tap installs raise before one succeeds.
    private static var testTapFaultsLeft = Int(ProcessInfo.processInfo.environment["BW_TEST_TAP_FAULTS"] ?? "") ?? 0
    private static func raiseTestTapFault() {
        guard testTapFaultsLeft > 0 else { return }
        testTapFaultsLeft -= 1
        NSException(name: .internalInconsistencyException, reason: "required condition is false: format.sampleRate == hwFormat.sampleRate (test)").raise()
    }

    /// On an iPhone, the engine can refuse to start with a Core Audio error (-10868, format not supported)
    /// while another app's audio has the hardware in a state the engine did not expect. The simulator
    /// never does: `BW_TEST_START_FAULTS` is how many starts fail that way before one succeeds.
    private static var testStartFaultsLeft = Int(ProcessInfo.processInfo.environment["BW_TEST_START_FAULTS"] ?? "") ?? 0
    private static func throwTestStartFault() throws {
        guard testStartFaultsLeft > 0 else { return }
        testStartFaultsLeft -= 1
        throw NSError(domain: "com.apple.coreaudio.avfaudio", code: -10868)
    }

    /// End-to-end tests replace what the microphone hears with a recording, so the same sentence
    /// arrives every time. The engine, the tap and everything after it run as usual.
    /// Set with the `BW_TEST_AUDIO_FILE` launch environment; remembered so a relaunch from the keyboard keeps it.
    private static let testSamples: [Float]? = {
        let key = "BW_TEST_AUDIO_FILE"
        if let fromEnvironment = ProcessInfo.processInfo.environment[key] {
            UserDefaults.standard.set(fromEnvironment, forKey: key)
        }
        guard
            let path = UserDefaults.standard.string(forKey: key), !path.isEmpty,
            let file = try? AVAudioFile(forReading: URL(fileURLWithPath: path)),
            file.processingFormat.sampleRate == sampleRate,
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
            (try? file.read(into: buffer)) != nil,
            let channel = buffer.floatChannelData?[0]
        else { return nil }
        return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }()
    private var testCursor = 0

    /// The next `count` samples of the recording, then silence once it has played through.
    private func nextTestSamples(_ count: Int) -> [Float]? {
        guard let recording = Self.testSamples else { return nil }
        return lock.withLock {
            let chunk = (testCursor..<testCursor + count).map { $0 < recording.count ? recording[$0] : 0 }
            testCursor += count
            return chunk
        }
    }
    #endif

    func snapshot() -> [Float] {
        lock.withLock { samples }
    }

    func end() -> [Float] {
        lock.withLock {
            isCollecting = false
            defer { samples = [] }
            return samples
        }
    }

    private func append(_ buffer: AVAudioPCMBuffer, conversion: Conversion) {
        guard lock.withLock({ isCollecting }) else { return }
        guard buffer.format.sampleRate > 0, let converter = conversion.converter(from: buffer.format) else { return }
        let outputFormat = conversion.outputFormat
        let ratio = outputFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 16
        guard let converted = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return }

        var consumed = false
        var error: NSError?
        converter.convert(to: converted, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, let channel = converted.floatChannelData?[0] else { return }
        var chunk = Array(UnsafeBufferPointer(start: channel, count: Int(converted.frameLength)))
        #if DEBUG
        if let recorded = nextTestSamples(chunk.count) { chunk = recorded }
        #endif
        lock.withLock { samples.append(contentsOf: chunk) }
        guard !chunk.isEmpty else { return }
        let meanSquare = chunk.reduce(Float(0)) { $0 + $1 * $1 } / Float(chunk.count)
        onLevel?(meanSquare.squareRoot())
    }

    enum CaptureError: LocalizedError {
        case unsupportedInputFormat
        /// With what AVAudioEngine said, for the diagnostics log.
        case microphoneNotReady(String)
        /// The engine refused to start, with Core Audio's error, for the diagnostics log.
        case engineDidNotStart(String)

        /// Both pass by themselves when iOS has finished reconfiguring audio.
        var isWorthRetrying: Bool {
            switch self {
            case .microphoneNotReady, .engineDidNotStart: true
            case .unsupportedInputFormat: false
            }
        }

        var errorDescription: String? {
            switch self {
            case .unsupportedInputFormat: "The microphone format is not supported."
            case .microphoneNotReady: "The microphone was not ready. Try again."
            case .engineDidNotStart: "The microphone could not start. If another app is playing or recording audio, pause it and try again."
            }
        }

        var failureReason: String? {
            switch self {
            case .microphoneNotReady(let reason), .engineDidNotStart(let reason): return reason
            case .unsupportedInputFormat: return nil
            }
        }
    }
}
