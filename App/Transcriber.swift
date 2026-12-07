import Foundation
import WhisperKit
import WisperCore

/// On-device Whisper. One instance owns the loaded model.
actor Transcriber {
    #if targetEnvironment(simulator)
    static let modelName = "tiny"
    #else
    static let modelName = "large-v3-v20240930_626MB"
    #endif

    /// Whisper follows the style of its prompt: mixed script, Simplified characters, punctuation.
    private static let mixedPrompt = "以下是普通话和 English 混合的句子，比如：我今天有一个 meeting，要 review 一下这个 feature。"

    private var kit: WhisperKit?
    private var mixedPromptTokens: [Int] = []
    private var lastPass: Task<Void, Never>?

    var isReady: Bool { kit != nil }

    func prepare(onDownloadProgress: @escaping @Sendable (Double) -> Void) async throws {
        guard kit == nil else { return }
        let folder = try await WhisperKit.download(variant: Self.modelName) { progress in
            onDownloadProgress(progress.fractionCompleted)
        }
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

    /// Passes run one at a time, in order. WhisperKit decodes with shared state, and an
    /// actor alone does not prevent overlap because it is reentrant at every `await`.
    func transcribe(_ samples: [Float], mode: LanguageMode) async throws -> String {
        guard let kit else { throw TranscriberError.modelNotLoaded }
        let samples = SilenceTrimmer.trim(samples, sampleRate: 16_000)
        let previous = lastPass
        let pass = Task { () throws -> String in
            await previous?.value
            return try await self.decode(samples, mode: mode, kit: kit)
        }
        lastPass = Task { _ = try? await pass.value }
        return try await pass.value
    }

    private func decode(_ samples: [Float], mode: LanguageMode, kit: WhisperKit) async throws -> String {
        var options = options(for: mode)
        var results = try await kit.transcribe(audioArray: samples, decodeOptions: options)
        if mode == .mixedChineseEnglish, let heard = results.first?.language, !["zh", "en"].contains(heard) {
            // A few words of Chinese can be taken for Japanese or Cantonese. This mode has two languages.
            options.language = "zh"
            options.detectLanguage = false
            results = try await kit.transcribe(audioArray: samples, decodeOptions: options)
        }
        var text = Self.text(from: results)
        if text.isEmpty, !options.promptTokens.isNilOrEmpty {
            // A prompt can make Whisper end the segment at once. Speech is worth a second pass without it.
            options.promptTokens = nil
            text = try await Self.text(from: kit.transcribe(audioArray: samples, decodeOptions: options))
        }
        return text
    }

    private static func text(from results: [TranscriptionResult]) -> String {
        results.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func options(for mode: LanguageMode) -> DecodingOptions {
        var options = DecodingOptions(task: .transcribe, temperature: 0, skipSpecialTokens: true, withoutTimestamps: true)
        // Whisper hears 30 s at a time. Longer dictations are split at a pause; cut at exactly 30 s,
        // a word is cut in half and a last piece of a second or two comes out wrong or not at all.
        options.chunkingStrategy = .vad
        switch mode {
        case .mixedChineseEnglish:
            // Whisper picks the language of each dictation. Told that it is Chinese, it loses a sentence
            // that is all English or writes Chinese nonsense for it. The prompt keeps English words as
            // spoken inside Chinese, and the characters Simplified.
            options.language = nil
            options.detectLanguage = true
            options.usePrefillPrompt = true
            options.promptTokens = mixedPromptTokens
        case .automatic:
            options.language = nil
            options.detectLanguage = true
        case .english:
            options.language = "en"
            options.usePrefillPrompt = true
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
