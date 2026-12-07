import AVFoundation
import WisperCore

/// Keeps the microphone engine running and collects 16 kHz mono samples between `begin` and `end`.
final class AudioCapture: @unchecked Sendable {
    static let sampleRate: Double = 16_000

    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var samples: [Float] = []
    private var isCollecting = false
    private var lastTick = Date.distantPast

    #if DEBUG
    init() {
        // Read at launch, so that a test's choice of recording holds from the first moment.
        _ = Self.testSamples
    }
    #endif

    /// Called from the audio thread about twice a second while the engine delivers audio.
    /// It is the proof that the session is alive: a background app's main thread is throttled.
    var onAudioTick: (@Sendable () -> Void)?
    /// Called from the audio thread with the loudness (RMS) of each buffer while collecting.
    var onLevel: (@Sendable (Float) -> Void)?

    /// Starts the microphone. iOS only allows this while the app is in the foreground.
    func startEngine() throws {
        guard !engine.isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true)
        try installTapAndStart()
    }

    /// Brings the engine back after iOS stopped it for a route change, such as headphones connecting.
    /// The session stays as it is: reconfiguring it from the background fails.
    func restartEngine() throws {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try installTapAndStart()
    }

    private func installTapAndStart() throws {
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard
            inputFormat.sampleRate > 0,
            let outputFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Self.sampleRate, channels: 1, interleaved: false),
            let converter = AVAudioConverter(from: inputFormat, to: outputFormat)
        else { throw CaptureError.unsupportedInputFormat }

        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
            self?.tick()
            self?.append(buffer, converter: converter, outputFormat: outputFormat)
        }
        engine.prepare()
        try engine.start()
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
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        _ = end()
    }

    /// The engine whose configuration changes the owner should watch.
    var engineForNotifications: AVAudioEngine { engine }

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

    private func append(_ buffer: AVAudioPCMBuffer, converter: AVAudioConverter, outputFormat: AVAudioFormat) {
        guard lock.withLock({ isCollecting }) else { return }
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
        var errorDescription: String? { "The microphone format is not supported." }
    }
}
