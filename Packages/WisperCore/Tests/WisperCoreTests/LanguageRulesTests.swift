import XCTest
@testable import WisperCore

final class LanguageRulesTests: XCTestCase {
    func testChineseSpeakersGetTheirPassFirst() {
        XCTAssertEqual(LanguageRules.firstPass(known: ["zh", "en"]), .chineseAndEnglish)
        XCTAssertEqual(LanguageRules.firstPass(known: ["en"]), .plain)
        XCTAssertEqual(LanguageRules.firstPass(known: []), .plain)
    }

    func testChineseAndEnglishNeedNoSecondPassForAChineseSpeaker() {
        for language in ["zh", "en"] {
            XCTAssertNil(LanguageRules.secondPass(after: .chineseAndEnglish, detected: language, seconds: 4, known: ["zh", "en"]))
        }
    }

    func testAnotherLanguageIsTranscribedPlainly() {
        XCTAssertEqual(LanguageRules.secondPass(after: .chineseAndEnglish, detected: "es", seconds: 4, known: ["zh", "en"]), .plain)
        XCTAssertNil(LanguageRules.secondPass(after: .plain, detected: "es", seconds: 4, known: ["en"]))
        XCTAssertNil(LanguageRules.secondPass(after: .plain, detected: "en", seconds: 4, known: ["en"]))
    }

    func testChineseFromSomeoneNotKnownToSpeakItGetsThePrompt() {
        XCTAssertEqual(LanguageRules.secondPass(after: .plain, detected: "zh", seconds: 4, known: ["en"]), .chineseAndEnglish)
    }

    func testTheGuessForAVeryShortDictationIsNotBelieved() {
        // 对, heard as Vietnamese.
        XCTAssertNil(LanguageRules.secondPass(after: .chineseAndEnglish, detected: "vi", seconds: 1.0, known: ["zh", "en"]))
        XCTAssertNil(LanguageRules.secondPass(after: .plain, detected: "zh", seconds: 1.0, known: ["en"]))
        // Unless it is a language the user is known to speak.
        XCTAssertEqual(LanguageRules.secondPass(after: .chineseAndEnglish, detected: "ja", seconds: 1.0, known: ["zh", "ja"]), .plain)
        XCTAssertEqual(LanguageRules.secondPass(after: .plain, detected: "zh", seconds: 1.0, known: ["zh"]), .chineseAndEnglish)
    }

    func testSystemLanguagesBecomeWhisperCodes() {
        XCTAssertEqual(LanguageRules.codes(fromPreferredLanguages: ["zh-Hans-CN", "en-US", "es_MX", "ja"]), ["zh", "en", "es", "ja"])
    }
}
