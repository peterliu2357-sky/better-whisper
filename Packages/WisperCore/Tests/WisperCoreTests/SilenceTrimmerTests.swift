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

final class WordLengthTests: XCTestCase {
    func testEnglishWordWithTrailingSpace() {
        XCTAssertEqual(wordLength(before: "review this feature "), 8)
        XCTAssertEqual(wordLength(before: "review this feature"), 7)
    }

    /// What the system keyboard took, piece by piece, from these texts while delete was held.
    func testTheSamePiecesAsTheSystemKeyboard() {
        let recorded = [
            ["Say ", "hello, ", "world! ", "It's ", "4:", "30 ", "- ", "okay? ", "(", "maybe) ", "well-", "known ", "e.", "g. ", "a_", "b ", "x@", "y.", "com ", "\"", "so\" ", "it... ", "one "],
            ["first ", "line\n", "second ", "line\n\n", "fourth  ", "line   ", "wide ", "one "],
            ["costs ", "3.5 ", "or ", "1,000 ", "at ", "10:", "30 ", "for ", "word,", "word ", "and/", "or ", "A+", "B ", "= ", "$", "20 ", "#", "tag ", "one "],
            ["“", "quoted” ", "don’t ", "wow!!! ", "👍", "👍", "👍 ", "yes", "😀", "no ", "hi ", ":-) ", "(", "see ", "[", "1]) ", "end ", "-- ", "one "],
            ["good ", "👍🏽 ", "morning ", "👨‍👩‍👧 ", "all "],
            ["我", "今天", "有", "一", "个", "会议，", "要", "看", "一下", "这个", "功能。", "好", "的 ", "mixed ", "中文 ", "words "],
            ["他", "说：“", "可以！”", "然后", "一", "个", "meeting", "要", "review", "一下", "feature。。", "今天", "的", "天气", "怎么样？", "我们", "明天", "再", "讨论 ", "one "],
        ]
        for pieces in recorded {
            var text = pieces.joined()
            for piece in pieces.reversed() {
                XCTAssertEqual(String(text.suffix(wordLength(before: text))), piece, "at the end of \(text.suffix(20))")
                text = String(text.dropLast(piece.count))
            }
        }
    }

    /// The same in a field that tidies up the spaces, which is what a field does unless its app says otherwise.
    func testTheSamePiecesInAFieldThatTidiesUp() {
        let recorded = [
            ["alpha ", " beta  ", " gamma \n", " delta,", " epsilon. ", " Zeta", " (", "eta)", " theta", " o"],
            ["Say", " hello,", " world!", " It's", " 4:", "30", " -", " okay?", " (", "maybe)", " well-", "known", " e.", "g.", " a_", "b", " x@", "y.", "com", " \"", "so\"", " it...", " one", " tw"],
            ["first", " line\n", "second", " line\n", "\nfourth ", " line  ", " wide", " one", " tw"],
            ["“", "quoted”", " don’t", " wow!!!", " 👍", "👍", "👍", " yes", "😀", "no", " hi", " :-)", " (", "see", " [", "1])", " end", " --", " one", " tw"],
        ]
        for pieces in recorded {
            var text = pieces.joined()
            for piece in pieces.reversed() {
                XCTAssertEqual(String(text.suffix(wordLength(before: text, tidyingUp: true))), piece, "at the end of \(text.suffix(20))")
                text = String(text.dropLast(piece.count))
            }
        }
    }

    func testTheHoldSpeedsUpAsOnTheSystemKeyboard() {
        XCTAssertEqual(DeleteHold.wait(after: 0), 0.59)
        XCTAssertEqual(DeleteHold.words(at: 20), 0)
        XCTAssertEqual(DeleteHold.words(at: 21), 2)
        // Twenty single characters, the last 2.5 seconds after the finger went down, then words.
        XCTAssertEqual((0..<21).reduce(0) { $0 + DeleteHold.wait(after: $1) }, 2.59, accuracy: 0.001)
        XCTAssertEqual(DeleteHold.wait(after: 21), 0.35)
    }

    func testEnglishWordAfterChinese() {
        XCTAssertEqual(wordLength(before: "一个meeting"), 7)
    }

    func testEmptyTextStillDeletesOne() {
        XCTAssertEqual(wordLength(before: ""), 1)
    }
}

final class KeepAliveTests: XCTestCase {
    private let lastUse = Date(timeIntervalSince1970: 1_000_000)

    func testTheSessionEndsTheChosenTimeAfterTheLastUse() {
        XCTAssertEqual(KeepAlive.fifteenMinutes.sessionEnd(after: lastUse), lastUse.addingTimeInterval(15 * 60))
        XCTAssertEqual(KeepAlive.oneHour.sessionEnd(after: lastUse), lastUse.addingTimeInterval(60 * 60))
    }

    func testUntilTurnedOffNeverEnds() {
        XCTAssertNil(KeepAlive.untilTurnedOff.sessionEnd(after: lastUse))
    }

    func testOneHourIsWhatANewUserGets() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = SharedStore(directory: directory)
        XCTAssertEqual(store.keepAlive, .oneHour)
        store.keepAlive = .untilTurnedOff
        XCTAssertEqual(SharedStore(directory: directory).keepAlive, .untilTurnedOff)
    }

    func testAMinuteCanBeShortenedForTests() {
        XCTAssertEqual(KeepAlive.fifteenMinutes.sessionEnd(after: lastUse, minute: 1), lastUse.addingTimeInterval(15))
    }
}
