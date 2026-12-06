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

    var isReady: Bool { kit != nil }

    func prepare(onDownloadProgress: @escaping @Sendable (Double) -> Void) async throws {
        guard kit == nil else { return }
        let folder = try await WhisperKit.download(variant: Self.modelName) { progress in
            onDownloadProgress(progress.fractionCompleted)
        }
        let loaded = try await WhisperKit(WhisperKitConfig(modelFolder: folder.path, verbose: false, prewarm: true, load: true, download: false))
        if let tokenizer = loaded.tokenizer {
            mixedPromptTokens = tokenizer.encode(text: " " + Self.mixedPrompt)
                .filter { $0 < tokenizer.specialTokens.specialTokenBegin }
        }
        kit = loaded
    }

    func transcribe(_ samples: [Float], mode: LanguageMode) async throws -> String {
        guard let kit else { throw TranscriberError.modelNotLoaded }
        let results = try await kit.transcribe(audioArray: samples, decodeOptions: options(for: mode))
        return results.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func options(for mode: LanguageMode) -> DecodingOptions {
        var options = DecodingOptions(task: .transcribe, temperature: 0, skipSpecialTokens: true, withoutTimestamps: true)
        switch mode {
        case .mixedChineseEnglish:
            // Forcing Chinese keeps English words as spoken; auto detect would pick one language per utterance.
            options.language = "zh"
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
