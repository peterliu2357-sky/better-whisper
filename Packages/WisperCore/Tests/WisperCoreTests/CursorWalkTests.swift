import XCTest
@testable import WisperCore

final class CursorWalkTests: XCTestCase {
    /// Every character is 10 pt wide, a line 20 pt high and as long as `line`.
    private func walk(_ before: String, _ after: String = "", line: Double = 1000) -> CursorWalk {
        CursorWalk(before: before, after: after, lineWidth: line, lineHeight: 20) { _ in 10 }
    }

    /// Slowly, so that the cursor goes as far as the finger.
    private func slide(_ walk: inout CursorWalk, _ dx: Double, _ dy: Double = 0) -> Int {
        (0..<40).reduce(0) { sum, _ in sum + walk.move(dx: dx / 40, dy: dy / 40, seconds: 0.1) }
    }

    func testTheCursorGoesAsFarAsASlowFinger() {
        var walk = walk("one two three", " four")
        XCTAssertEqual(slide(&walk, -32), -3)
        XCTAssertEqual(slide(&walk, 32), 3)
        XCTAssertEqual(slide(&walk, 48), 5)
    }

    /// To whichever gap is nearer.
    func testHalfALetterIsEnough() {
        var walk = walk("one two")
        XCTAssertEqual(slide(&walk, -4), 0)
        XCTAssertEqual(slide(&walk, -2), -1)
    }

    func testAFastFingerGoesFurther() {
        var slow = walk(String(repeating: "a", count: 90)), fast = slow
        XCTAssertEqual((0..<40).reduce(0) { sum, _ in sum + slow.move(dx: -4, dy: 0, seconds: 0.1) }, -16)
        let far = (0..<40).reduce(0) { sum, _ in sum + fast.move(dx: -4, dy: 0, seconds: 0.005) }
        XCTAssertLessThanOrEqual(far, -24)
        XCTAssertGreaterThanOrEqual(far, -28)
    }

    /// What the finger does beyond the end is forgotten: on the way back the cursor comes along at once.
    func testTheWayBackBeginsAtOnce() {
        var walk = walk("one")
        XCTAssertEqual(slide(&walk, -200), -3)
        XCTAssertTrue(walk.wantsToGoBack)
        XCTAssertEqual(slide(&walk, 20), 2)
        XCTAssertFalse(walk.wantsToGoBack)
        XCTAssertEqual(slide(&walk, 200), 1)
        XCTAssertTrue(walk.wantsToGoOn)
    }

    func testUpAndDownByLines() {
        var walk = walk("aaaaaaaa\nbb\ncccccc")
        // Into the short line, at its end; then on to where the finger is in the long one.
        XCTAssertEqual(slide(&walk, 0, -12), -7)
        XCTAssertEqual(slide(&walk, 0, -20), -5)
        XCTAssertEqual(slide(&walk, 0, 36), 12)
    }

    func testALineEndsWhereItEnds() {
        var walk = walk("one\ntwo")
        XCTAssertEqual(slide(&walk, -300), -3)
        XCTAssertFalse(walk.wantsToGoBack)
        XCTAssertEqual(slide(&walk, 0, -30), -4)
        XCTAssertEqual(slide(&walk, 300), 3)
        XCTAssertFalse(walk.wantsToGoOn)
    }

    /// Where an app breaks its lines is a guess, so nothing stops there.
    func testLongLinesAreBrokenBetweenWords() {
        var walk = walk("aaaa bbbb cccc", line: 100)
        // cccc is the second line.
        XCTAssertEqual(slide(&walk, 0, -20), -10)
        XCTAssertEqual(slide(&walk, 100), 10)
        XCTAssertEqual(slide(&walk, -60), -6)
    }

    func testAnEmojiIsOneStepHoweverLong() {
        var walk = walk("a\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}b")
        XCTAssertEqual(slide(&walk, -10), -1)
        XCTAssertEqual(slide(&walk, -10), -8)
        XCTAssertEqual(slide(&walk, -10), -1)
    }

    func testNothingToGoTo() {
        var walk = walk("")
        XCTAssertEqual(slide(&walk, -50, -50), 0)
        XCTAssertTrue(walk.wantsToGoBack)
    }
}
