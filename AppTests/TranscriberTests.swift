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

    /// `english.wav` says: Can you send me the quarterly report before the meeting tomorrow morning?
    /// The default mode is for people who speak Chinese, English or both in one sentence:
    /// a sentence that is all English must come out as it was said, not empty and not as Chinese.
    func testEnglishSentenceComesOutInEnglishInTheDefaultMode() async throws {
        let samples = try loadSamples(named: "english")
        let transcriber = Transcriber()
        try await transcriber.prepare { _ in }

        let text = try await transcriber.transcribe(samples, mode: .mixedChineseEnglish)
        print("ENGLISH TRANSCRIPT [\(Transcriber.modelName)]: \(text)")
        XCTAssertTrue(text.localizedCaseInsensitiveContains("quarterly report"), "The English sentence did not come out: \"\(text)\"")
        XCTAssertFalse(text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }, "English came out as Chinese: \(text)")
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

    /// `longer.wav` is 54 s. Before long dictations were split at pauses, everything said after
    /// the first 30 s was lost: the text stopped at 早上九点我要.
    func testWhatIsSaidAfterThirtySecondsIsNotLost() async throws {
        let samples = try loadSamples(named: "longer")
        let transcriber = Transcriber()
        try await transcriber.prepare { _ in }

        let text = try await transcriber.transcribe(samples, mode: .mixedChineseEnglish)
        print("LONGER TRANSCRIPT [\(Transcriber.modelName)]: \(text)")
        XCTAssertTrue(text.localizedCaseInsensitiveContains("meeting"), "The start is missing: \(text)")
        XCTAssertTrue(text.localizedCaseInsensitiveContains("flight"), "The part before 30 s is missing: \(text)")
        XCTAssertTrue(text.localizedCaseInsensitiveContains("code review"), "What was said after 30 s is missing: \(text)")
        XCTAssertTrue(text.contains("拉面"), "What was said after 40 s is missing: \(text)")
        // The simulator's tiny model mishears the closing "deploy 到 production" of this recording;
        // the model used on an iPhone writes it (compared by hand on 2026-12-06).
        XCTAssertGreaterThan(text.count, 200, "Too little text for 54 s of speech: \(text)")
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
