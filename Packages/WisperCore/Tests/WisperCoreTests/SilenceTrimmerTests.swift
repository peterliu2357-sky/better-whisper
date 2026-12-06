import XCTest
@testable import WisperCore

final class SilenceTrimmerTests: XCTestCase {
    private let rate = 16_000.0
    private func tone(_ seconds: Double, level: Float) -> [Float] {
        (0..<Int(seconds * rate)).map { level * sin(Float($0) * 0.3) }
    }

    func testCutsLongSilenceAfterSpeechButKeepsAMargin() {
        let speech = tone(2, level: 0.5)
        let trimmed = SilenceTrimmer.trim(speech + [Float](repeating: 0, count: Int(30 * rate)), sampleRate: rate)
        XCTAssertEqual(Double(trimmed.count) / rate, 2.4, accuracy: 0.05)
    }

    func testCutsRoomNoiseAroundSpeech() {
        let noise = tone(5, level: 0.004)
        let trimmed = SilenceTrimmer.trim(noise + tone(2, level: 0.5) + noise, sampleRate: rate)
        XCTAssertEqual(Double(trimmed.count) / rate, 2.8, accuracy: 0.05)
    }

    func testKeepsQuietSpeechAndPausesInside() {
        let samples = tone(1, level: 0.02) + [Float](repeating: 0, count: Int(3 * rate)) + tone(1, level: 0.02)
        XCTAssertEqual(SilenceTrimmer.trim(samples, sampleRate: rate).count, samples.count)
    }

    func testLeavesSilenceAlone() {
        let silence = [Float](repeating: 0, count: 1000)
        XCTAssertEqual(SilenceTrimmer.trim(silence, sampleRate: rate), silence)
    }
}
