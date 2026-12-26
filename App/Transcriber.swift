import Foundation
import WhisperKit
import WisperCore

/// On-device Whisper. One instance owns the loaded model.
actor Transcriber {
    #if targetEnvironment(simulator)
    static let modelName = "tiny"
    #else
    // The largest that is known to fit in a keyboard, which iOS ends at about 176 MB: it took 91 MB on the iPhone Duo.
    static let modelName = "small_216MB"
    #endif

    /// Whisper follows the style of its prompt: mixed script, Simplified characters, punctuation.
    private static let mixedPrompt = "以下是普通话和 English 混合的句子，比如：我今天有一个 meeting，要 review 一下这个 feature。"

    private var kit: WhisperKit?
    private var mixedPromptTokens: [Int] = []
    private var lastPass: Task<Void, Never>?

    var isReady: Bool { kit != nil }

    /// Where the model lies for the app and the keyboard alike.
    static func folder(in store: SharedStore) -> URL { store.labModels.appendingPathComponent(modelName, isDirectory: true) }
    static func isDownloaded(in store: SharedStore) -> Bool {
        FileManager.default.fileExists(atPath: folder(in: store).appendingPathComponent("AudioEncoder.mlmodelc").path)
    }

    /// Downloads the model if it is not on the iPhone yet, puts it where the keyboard can load it too, and loads it.
    func prepare(onDownloadProgress: @escaping @Sendable (Double) -> Void) async throws {
        guard kit == nil else { return }
        let store = SharedStore.appGroup
        let target = Self.folder(in: store)
        if !Self.isDownloaded(in: store) {
            let downloaded = try await WhisperKit.download(variant: Self.modelName) { progress in
                onDownloadProgress(progress.fractionCompleted)
            }
            try FileManager.default.createDirectory(at: store.labModels, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.copyItem(at: downloaded, to: target)
            // The keyboard's copy is the one that is used.
            try? FileManager.default.removeItem(at: downloaded)
        }
        try await prepare(folder: target)
    }

    /// Loads a model that is already on the iPhone.
    func prepare(folder: URL) async throws {
        guard kit == nil else { return }
        // Dictation runs while the app is in the background, where iOS refuses GPU work.
        // WhisperKit computes the spectrogram on the GPU by default, so keep every stage off it.
        let compute = ModelComputeOptions(melCompute: .cpuOnly, audioEncoderCompute: .cpuAndNeuralEngine, textDecoderCompute: .cpuAndNeuralEngine)
        let loaded = try await WhisperKit(WhisperKitConfig(modelFolder: folder.path, computeOptions: compute, verbose: false, prewarm: true, load: true, download: false))
        if let tokenizer = loaded.tokenizer {
            mixedPromptTokens = tokenizer.encode(text: " " + Self.mixedPrompt)
                .filter { $0 < tokenizer.specialTokens.specialTokenBegin }
        }
        kit = loaded
    }

    struct Outcome: Sendable {
        var text: String
        /// The language Whisper heard, and whether the dictation was long enough to believe it.
        var language: String?
        var languageIsTrusted: Bool
    }

    /// `known` are the languages this user speaks, see `LanguageRules`.
    /// Passes run one at a time, in order. WhisperKit decodes with shared state, and an
    /// actor alone does not prevent overlap because it is reentrant at every `await`.
    func transcribe(_ samples: [Float], known: Set<String>) async throws -> Outcome {
        guard let kit else { throw TranscriberError.modelNotLoaded }
        let samples = SilenceTrimmer.trim(samples, sampleRate: 16_000)
        let previous = lastPass
        let pass = Task { () throws -> Outcome in
            await previous?.value
            return try await self.decode(samples, known: known, kit: kit)
        }
        lastPass = Task { _ = try? await pass.value }
        return try await pass.value
    }

    private func decode(_ samples: [Float], known: Set<String>, kit: WhisperKit) async throws -> Outcome {
        let seconds = Double(samples.count) / 16_000
        let first = LanguageRules.firstPass(known: known)
        var options = options(for: first)
        var results = try await kit.transcribe(audioArray: samples, decodeOptions: options)
        var heard = results.first?.language
        if let language = heard, let second = LanguageRules.secondPass(after: first, detected: language, seconds: seconds, known: known) {
            options = self.options(for: second)
            results = try await kit.transcribe(audioArray: samples, decodeOptions: options)
            // The plain pass hears the language without the prompt pulling at it.
            if second == .plain { heard = results.first?.language ?? heard }
        }
        var text = Self.text(from: results)
        if text.isEmpty, !options.promptTokens.isNilOrEmpty {
            // A prompt can make Whisper end the segment at once. Speech is worth another pass without it.
            options.promptTokens = nil
            text = try await Self.text(from: kit.transcribe(audioArray: samples, decodeOptions: options))
        }
        return Outcome(text: text, language: heard, languageIsTrusted: seconds >= LanguageRules.trustedSeconds)
    }

    private static func text(from results: [TranscriptionResult]) -> String {
        results.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func options(for pass: LanguageRules.Pass) -> DecodingOptions {
        var options = DecodingOptions(task: .transcribe, temperature: 0, skipSpecialTokens: true, withoutTimestamps: true)
        // Whisper hears 30 s at a time. Longer dictations are split at a pause; cut at exactly 30 s,
        // a word is cut in half and a last piece of a second or two comes out wrong or not at all.
        options.chunkingStrategy = .vad
        // Whisper picks the language of each dictation.
        options.language = nil
        options.detectLanguage = true
        options.usePrefillPrompt = true
        if pass == .chineseAndEnglish {
            // The prompt keeps English words as spoken inside Chinese, and the characters Simplified.
            options.promptTokens = mixedPromptTokens
        }
        return options
    }

    enum TranscriberError: LocalizedError {
        case modelNotLoaded
        var errorDescription: String? { "The speech model is not loaded yet." }
    }
}

private extension Optional where Wrapped == [Int] {
    var isNilOrEmpty: Bool { self?.isEmpty ?? true }
}
