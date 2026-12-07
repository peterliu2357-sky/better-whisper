import AVFoundation
import WisperCore
import XCTest
@testable import BetterWisper

/// Runs the real model on a recorded mixed Chinese and English sentence.
/// `mixed.wav` says: 我今天有一个 meeting，要 review 一下这个 feature。
final class TranscriberTests: XCTestCase {
    func testTranscribesMixedSpeechInEveryLanguageMode() async throws {
        let samples = try loadSamples(named: "mixed")
        let transcriber = Transcriber()
        try await transcriber.prepare { _ in }

        for mode in LanguageMode.allCases {
            let text = try await transcriber.transcribe(samples, mode: mode)
            print("TRANSCRIPT [\(Transcriber.modelName)] [\(mode.rawValue)]: \(text)")
            XCTAssertFalse(text.isEmpty, "\(mode) produced no text")
        }
    }

    /// The live preview and the final pass can ask for a transcription at the same moment.
    func testOverlappingTranscriptionsBothSucceed() async throws {
        let samples = try loadSamples(named: "mixed")
        let transcriber = Transcriber()
        try await transcriber.prepare { _ in }

        async let first = transcriber.transcribe(samples, mode: .mixedChineseEnglish)
        async let second = transcriber.transcribe(samples, mode: .mixedChineseEnglish)
        async let third = transcriber.transcribe(samples, mode: .mixedChineseEnglish)
        let texts = try await [first, second, third]

        print("OVERLAPPING TRANSCRIPTS: \(texts)")
        XCTAssertEqual(Set(texts).count, 1, "overlapping passes disagreed: \(texts)")
        XCTAssertTrue(texts[0].localizedCaseInsensitiveContains("meeting"), texts[0])
    }

    /// `long.wav` is 31 s of speech that ends: 最后一件事，记得提醒我明天早上要 deploy 到 production。
    /// Whisper hears 30 s at a time, so the end of a longer dictation is where words get lost.
    func testLongDictationKeepsItsLastWords() async throws {
        let samples = try loadSamples(named: "long")
        XCTAssertGreaterThan(samples.count, 16_000 * 31)
        let transcriber = Transcriber()
        try await transcriber.prepare { _ in }

        // The words that end the dictation fall in a different place of Whisper's 30 s window each time.
        var lost: [String] = []
        for tenths in stride(from: 0, through: 24, by: 3) {
            let cut = Double(tenths) / 10
            let part = Array(samples.dropFirst(Int(cut * 16_000)))
            let text = try await transcriber.transcribe(part, mode: .mixedChineseEnglish)
            let seconds = String(format: "%.1f", Double(part.count) / 16_000)
            print("LONG TRANSCRIPT [\(Transcriber.modelName)] \(seconds) s: \(text)")
            if cut == 0 {
                XCTAssertTrue(text.localizedCaseInsensitiveContains("meeting"), "The start is missing: \(text)")
                XCTAssertTrue(text.localizedCaseInsensitiveContains("flight"), "The middle is missing: \(text)")
            }
            if !text.localizedCaseInsensitiveContains("production") { lost.append("\(seconds) s: …\(text.suffix(30))") }
        }
        XCTAssertTrue(lost.isEmpty, "The last words are missing from dictations of these lengths:\n\(lost.joined(separator: "\n"))")
    }

    private func loadSamples(named name: String) throws -> [Float] {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "wav"))
        let file = try AVAudioFile(forReading: url)
        XCTAssertEqual(file.processingFormat.sampleRate, 16_000)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        let channel = try XCTUnwrap(buffer.floatChannelData?[0])
        return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }
}
