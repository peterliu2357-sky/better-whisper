import AVFoundation
import Foundation
import WhisperKit
import WisperCore

// Usage: LanguageBench <huggingface folder> <folder of 16 kHz mono wav files> [output.json]
// The huggingface folder holds models/argmaxinc/whisperkit-coreml/<model> and models/openai/whisper-large-v3.

let arguments = CommandLine.arguments
guard arguments.count >= 3 else { fatalError("usage: LanguageBench <huggingface folder> <wav folder> [output.json]") }
let base = URL(fileURLWithPath: arguments[1])
let wavFolder = URL(fileURLWithPath: arguments[2])
let modelName = "large-v3-v20240930_626MB"
let modelFolder = base.appendingPathComponent("models/argmaxinc/whisperkit-coreml/openai_whisper-\(modelName)")

let currentPrompt = "以下是普通话和 English 混合的句子，比如：我今天有一个 meeting，要 review 一下这个 feature。"
let shortPrompt = "以下是普通话的句子，夹杂 English 单词。"

func load(_ url: URL) throws -> [Float] {
    let file = try AVAudioFile(forReading: url)
    precondition(file.processingFormat.sampleRate == 16_000, "\(url.lastPathComponent) is not 16 kHz")
    let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
    try file.read(into: buffer)
    return Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
}

let kit = try await WhisperKit(WhisperKitConfig(modelFolder: modelFolder.path, tokenizerFolder: base, verbose: false, prewarm: true, load: true, download: false))
let tokenizer = kit.tokenizer!
func tokens(_ prompt: String) -> [Int] {
    tokenizer.encode(text: " " + prompt).filter { $0 < tokenizer.specialTokens.specialTokenBegin }
}
let currentTokens = tokens(currentPrompt), shortTokens = tokens(shortPrompt)

/// The options the app uses, with or without a prompt.
func options(prompt: [Int]?) -> DecodingOptions {
    var options = DecodingOptions(task: .transcribe, temperature: 0, skipSpecialTokens: true, withoutTimestamps: true)
    options.chunkingStrategy = .vad
    options.language = nil
    options.detectLanguage = true
    options.usePrefillPrompt = true
    options.promptTokens = prompt
    return options
}

struct Run { var text: String; var language: String; var passes: Int }

func pass(_ samples: [Float], prompt: [Int]?) async throws -> (text: String, language: String) {
    let results = try await kit.transcribe(audioArray: samples, decodeOptions: options(prompt: prompt))
    let text = results.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
    return (text, results.first?.language ?? "-")
}

func isMostlyChinese(_ text: String) -> Bool {
    let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
    guard !letters.isEmpty else { return false }
    let chinese = letters.filter { (0x4E00...0x9FFF).contains($0.value) }.count
    return Double(chinese) / Double(letters.count) > 0.5
}

let known: Set<String> = ["zh", "en"]

let variants: [(name: String, run: ([Float]) async throws -> Run)] = [
    ("A no prompt", { samples in
        let plain = try await pass(samples, prompt: nil)
        return Run(text: plain.text, language: plain.language, passes: 1)
    }),
    ("B current (prompt first, rules)", { samples in
        let seconds = Double(samples.count) / 16_000
        var result = try await pass(samples, prompt: currentTokens)
        var passes = 1
        if let second = LanguageRules.secondPass(after: .chineseAndEnglish, detected: result.language, seconds: seconds, known: known), second == .plain {
            result = try await pass(samples, prompt: nil)
            passes += 1
        }
        if result.text.isEmpty {
            result.text = try await pass(samples, prompt: nil).text
            passes += 1
        }
        return Run(text: result.text, language: result.language, passes: passes)
    }),
    ("C1 detect first, prompt only for zh", { samples in
        let detected = try await kit.detectLangauge(audioArray: Array(samples.prefix(30 * 16_000))).language
        let result = try await pass(samples, prompt: detected == "zh" ? currentTokens : nil)
        return Run(text: result.text, language: detected, passes: 1)
    }),
    ("C2 no prompt, rerun with prompt if zh", { samples in
        let plain = try await pass(samples, prompt: nil)
        guard plain.language == "zh" else { return Run(text: plain.text, language: plain.language, passes: 1) }
        let prompted = try await pass(samples, prompt: currentTokens)
        return Run(text: prompted.text.isEmpty ? plain.text : prompted.text, language: plain.language, passes: 2)
    }),
    ("C3 current, plain rerun if en heard but Chinese written", { samples in
        var result = try await pass(samples, prompt: currentTokens)
        var passes = 1
        if !["zh", "en"].contains(result.language) || (result.language == "en" && isMostlyChinese(result.text)) || result.text.isEmpty {
            result = try await pass(samples, prompt: nil)
            passes += 1
        }
        return Run(text: result.text, language: result.language, passes: passes)
    }),
    ("C4 detect first, short prompt for zh", { samples in
        let detected = try await kit.detectLangauge(audioArray: Array(samples.prefix(30 * 16_000))).language
        let result = try await pass(samples, prompt: detected == "zh" ? shortTokens : nil)
        return Run(text: result.text, language: detected, passes: 1)
    }),
]

let files = try FileManager.default.contentsOfDirectory(at: wavFolder, includingPropertiesForKeys: nil)
    .filter { $0.pathExtension == "wav" }.sorted { $0.lastPathComponent < $1.lastPathComponent }

// One throwaway pass: the first decode after loading is slower than the rest.
if let first = files.first { _ = try await pass(load(first), prompt: nil) }

var rows: [[String: Any]] = []
for file in files {
    let samples = try load(file)
    let seconds = Double(samples.count) / 16_000
    print("\n== \(file.lastPathComponent) (\(String(format: "%.1f", seconds)) s)")
    for variant in variants {
        let began = Date()
        let run = try await variant.run(samples)
        let took = Date().timeIntervalSince(began)
        print("\(variant.name) | \(run.language) | \(run.passes) pass | \(String(format: "%.2f", took)) s | \(run.text)")
        rows.append(["file": file.lastPathComponent, "seconds": seconds, "variant": variant.name, "language": run.language, "passes": run.passes, "took": took, "text": run.text])
    }
}
if arguments.count > 3 {
    try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: arguments[3]))
}
