import AVFoundation
import Speech
import UIKit
import WisperCore

/// The experiment: a dictation recorded by a web page in the keyboard and transcribed in the keyboard,
/// with nothing asked of the app. It writes down what each step cost in time and memory.
@MainActor
final class LabDictation: LocalDictation {
    /// One for the whole keyboard process. iOS makes a new keyboard view in the same process now and then, and
    /// a second recorder loaded the model a second time: 161 MB, and iOS ended the keyboard.
    static let shared = LabDictation(store: .appGroup)

    let mic = WebMic()
    private let store: SharedStore
    private var mode = ""
    private var levels = AudioLevels()
    private var whisper: (variant: String, transcriber: Transcriber)?

    private init(store: SharedStore) {
        self.store = store
        mic.log = { [store] in store.log(.keyboard, "lab: \($0)") }
        store.log(.keyboard, "lab: keyboard may use \(Memory.availableMB) MB more, uses \(Memory.footprintMB) MB")
    }

    /// Loads the model as soon as the keyboard shows, so that the first dictation does not wait for it.
    /// iOS ends a keyboard that has been out of sight for a while, and the next one loads again.
    func warmUp() {
        guard whisper == nil, loading == nil, Transcriber.isDownloaded(in: store) else { return }
        // A moment later: the first keys of a keyboard that has just come up are not to wait behind the model.
        Task {
            try? await Task.sleep(for: .seconds(1))
            guard self.whisper == nil, self.loading == nil else { return }
            _ = try? await self.loadedWhisper(Transcriber.modelName)
        }
    }

    func start(mode: String, onLevels: @escaping (AudioLevels) -> Void, failed: @escaping (String) -> Void) {
        // One way only: the model the app put on the iPhone.
        let mode = mode.isEmpty ? "whisper:\(Transcriber.modelName)" : mode
        self.mode = mode
        levels = AudioLevels()
        let began = Date()
        mic.onLevel = { [weak self] rms in
            guard let self else { return }
            var rms = rms
            #if DEBUG
            // In end-to-end tests the waveform shows the recording that stands in for the microphone.
            if let heard = Self.testSamples(in: self.store) {
                let at = Int(Date().timeIntervalSince(began) * 16_000)
                let piece = at < heard.count ? heard[at..<min(at + 2048, heard.count)] : []
                rms = piece.isEmpty ? 0 : (piece.reduce(Float(0)) { $0 + $1 * $1 } / Float(piece.count)).squareRoot()
            }
            #endif
            self.levels.append(rms: rms, now: Date())
            onLevels(self.levels)
        }
        mic.onFailure = failed
        mic.start()
        // Loading takes longer than most people speak, so it starts with the recording.
        if mode.hasPrefix("whisper:") { Task { _ = try? await self.loadedWhisper(String(mode.dropFirst(8))) } }
    }

    func cancel() {
        Task { _ = await mic.stop() }
    }

    func finish(_ done: @escaping (String?, String?) -> Void) {
        Task {
            var samples = await mic.stop()
            #if DEBUG
            // End-to-end tests replace what the microphone heard with a recording, as long as the keyboard listened.
            if let heard = Self.testSamples(in: store) {
                samples = (0..<samples.count).map { $0 < heard.count ? heard[$0] : 0 }
            }
            #endif
            let seconds = Double(samples.count) / 16_000
            let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
            let audio = String(format: "%.1f s of audio, peak level %.3f", seconds, peak)
            store.log(.keyboard, "lab: recorded \(audio); uses \(Memory.footprintMB) MB, may use \(Memory.availableMB) MB more")
            #if DEBUG
            try? samples.withUnsafeBufferPointer { Data(buffer: $0) }.write(to: store.labAudio, options: .atomic)
            #endif
            guard samples.count > 4800, peak >= 0.01 else {
                done(nil, samples.isEmpty ? "No audio reached the keyboard." : "The microphone delivered silence.")
                return
            }
            let began = Date()
            do {
                // The web page hands over the microphone as it is, and that is quiet: the first real iPhone
                // gave a peak of 0.037. Speech that fills a quarter of the range or more is left alone.
                let gain = peak < 0.25 ? 0.5 / peak : 1
                if gain > 1 { store.log(.keyboard, "lab: quiet audio made \(String(format: "%.1f", gain)) times louder") }
                let text = try await transcribe(gain > 1 ? samples.map { $0 * gain } : samples)
                store.log(.keyboard, "lab: \(mode) gave \(text.count) characters in \(String(format: "%.1f", Date().timeIntervalSince(began))) s; uses \(Memory.footprintMB) MB, may use \(Memory.availableMB) MB more")
                done(FillerCleaner.clean(text), nil)
            } catch {
                store.log(.keyboard, "lab: \(mode) failed after \(String(format: "%.1f", Date().timeIntervalSince(began))) s: \(error)")
                done(nil, error.localizedDescription)
            }
        }
    }

    private func transcribe(_ samples: [Float]) async throws -> String {
        let parts = mode.split(separator: ":", maxSplits: 1).map(String.init)
        let argument = parts.count > 1 ? parts[1] : ""
        switch parts.first {
        case "record":
            let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
            return String(format: "[recorded %.1f s, peak %.3f]", Double(samples.count) / 16_000, peak)
        case "sf":
            return try await AppleSpeech.recognize(samples, locale: Locale(identifier: argument))
        case "analyzer":
            guard #available(iOS 26, *) else { throw LabError("SpeechAnalyzer needs iOS 26") }
            return try await AppleSpeech.analyze(samples, locale: Locale(identifier: argument))
        case "whisper":
            let languages = LanguageRules.codes(fromPreferredLanguages: Locale.preferredLanguages).union(store.spokenLanguages).union(["zh", "en"])
            return try await loadedWhisper(argument).transcribe(samples, known: languages).text
        default:
            throw LabError("unknown mode \(mode)")
        }
    }

    private var loading: Task<Transcriber, Error>?

    #if DEBUG
    private static var testAudio: (path: String, samples: [Float])?
    private static func testSamples(in store: SharedStore) -> [Float]? {
        guard let path = store.testAudioFile, !path.isEmpty else { return nil }
        if let testAudio, testAudio.path == path { return testAudio.samples }
        guard let file = try? AVAudioFile(forReading: URL(fileURLWithPath: path)), file.processingFormat.sampleRate == 16_000,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil, let channel = buffer.floatChannelData?[0] else { return nil }
        let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        testAudio = (path, samples)
        return samples
    }
    #endif

    private func loadedWhisper(_ variant: String) async throws -> Transcriber {
        if let whisper, whisper.variant == variant { return whisper.transcriber }
        if let loading { return try await loading.value }
        let store = store
        let task = Task { () throws -> Transcriber in
            let folder = store.labModels.appendingPathComponent(variant, isDirectory: true)
            guard FileManager.default.fileExists(atPath: folder.appendingPathComponent("AudioEncoder.mlmodelc").path) else { throw LabError("Open BetterWisper once, so that it can get the speech model.") }
            let began = Date()
            store.log(.keyboard, "lab: loading whisper \(variant); uses \(Memory.footprintMB) MB, may use \(Memory.availableMB) MB more")
            let transcriber = Transcriber()
            try await transcriber.prepare(folder: folder)
            store.log(.keyboard, "lab: whisper \(variant) loaded in \(String(format: "%.1f", Date().timeIntervalSince(began))) s; uses \(Memory.footprintMB) MB, may use \(Memory.availableMB) MB more")
            return transcriber
        }
        loading = task
        defer { loading = nil }
        let transcriber = try await task.value
        whisper = (variant, transcriber)
        return transcriber
    }
}

struct LabError: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

enum Memory {
    /// What iOS counts against the keyboard's limit.
    static var footprintMB: Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
    }

    /// How much more the keyboard may take before iOS ends it.
    static var availableMB: Int { Int(os_proc_available_memory() / 1_048_576) }
}

/// Apple's own recognizers, kept on the iPhone. Their models run in a process of iOS, not in the keyboard.
enum AppleSpeech {
    static func buffer(_ samples: [Float]) throws -> AVAudioPCMBuffer {
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { throw LabError("no audio buffer") }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        return buffer
    }

    static func recognize(_ samples: [Float], locale: Locale) async throws -> String {
        let status = SFSpeechRecognizer.authorizationStatus()
        guard status == .authorized else { throw LabError("speech recognition is not allowed (status \(status.rawValue)); allow it in the app") }
        guard let recognizer = SFSpeechRecognizer(locale: locale) else { throw LabError("no recognizer for \(locale.identifier)") }
        guard recognizer.isAvailable else { throw LabError("the recognizer for \(locale.identifier) is not available") }
        guard recognizer.supportsOnDeviceRecognition else { throw LabError("\(locale.identifier) cannot be recognized on this iPhone alone") }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        request.append(try buffer(samples))
        request.endAudio()
        return try await withCheckedThrowingContinuation { continuation in
            var isDone = false
            recognizer.recognitionTask(with: request) { result, error in
                guard !isDone else { return }
                if let result, result.isFinal {
                    isDone = true
                    continuation.resume(returning: result.bestTranscription.formattedString)
                } else if let error {
                    isDone = true
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    @available(iOS 26, *)
    static func analyze(_ samples: [Float], locale: Locale) async throws -> String {
        guard let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else { throw LabError("SpeechTranscriber has no \(locale.identifier)") }
        let transcriber = SpeechTranscriber(locale: supported, preset: .transcription)
        let installed = await Set(SpeechTranscriber.installedLocales.map { $0.identifier(.bcp47) })
        guard installed.contains(supported.identifier(.bcp47)) else { throw LabError("the model for \(supported.identifier) is not installed; install it in the app") }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { throw LabError("no audio format for SpeechTranscriber") }
        let source = try buffer(samples)
        var input = source
        if format != source.format {
            guard let converter = AVAudioConverter(from: source.format, to: format),
                  let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(source.frameLength) * format.sampleRate / source.format.sampleRate) + 1024) else { throw LabError("cannot convert to \(format)") }
            var given = false
            var failure: NSError?
            converter.convert(to: converted, error: &failure) { _, status in
                if given { status.pointee = .endOfStream; return nil }
                given = true
                status.pointee = .haveData
                return source
            }
            if let failure { throw failure }
            input = converted
        }
        let (stream, feed) = AsyncStream<AnalyzerInput>.makeStream()
        let collecting = Task { () throws -> String in
            var text = ""
            for try await result in transcriber.results where result.isFinal { text += String(result.text.characters) }
            return text
        }
        try await analyzer.start(inputSequence: stream)
        feed.yield(AnalyzerInput(buffer: input))
        feed.finish()
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        return try await collecting.value
    }
}
