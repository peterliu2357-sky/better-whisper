import XCTest
@testable import WisperCore

final class FillerCleanerTests: XCTestCase {
    func testRemovesFillers() {
        let cases: [(String, String)] = [
            ("嗯，我觉得这个 feature 可以", "我觉得这个 feature 可以"),
            ("我觉得，呃，明天有个 meeting", "我觉得，明天有个 meeting"),
            ("Um, so we should ship it", "So we should ship it"),
            ("I think, uh, the model is good", "I think, the model is good"),
            ("啊，这个不行", "这个不行"),
            ("然后，啊，我们再看", "然后，我们再看"),
        ]
        for (input, expected) in cases {
            XCTAssertEqual(FillerCleaner.clean(input), expected, input)
        }
    }

    func testKeepsRealWords() {
        for text in ["好啊，那就这样", "金额是一百", "The umbrella is humming", "我们用 Uber 去", "Hello world"] {
            XCTAssertEqual(FillerCleaner.clean(text), text)
        }
    }
}
