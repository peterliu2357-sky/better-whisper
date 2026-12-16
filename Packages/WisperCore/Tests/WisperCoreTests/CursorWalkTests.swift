import XCTest
@testable import WisperCore

final class CursorWalkTests: XCTestCase {
    /// Every character is 10 pt wide, a line 20 pt high and as long as `line`.
    private func walk(_ before: String, _ after: String = "", line: Double = 1000) -> CursorWalk {
        var walk = CursorWalk(before: before, after: after, lineWidth: line, lineHeight: 20) { _ in 10 }
        (walk.startIsKnown, walk.endIsKnown) = (true, true)
        return walk
    }

    private func move(_ walk: inout CursorWalk, _ dx: Double, _ dy: Double, _ seconds: Double) -> Int {
        walk.slide(dx: dx, dy: dy, seconds: seconds)
        XCTAssertNil(walk.lacks())
        return walk.follow()
    }

    /// Slowly, so that the cursor goes as far as the finger.
    private func slide(_ walk: inout CursorWalk, _ dx: Double, _ dy: Double = 0) -> Int {
        let steps = max(1, (abs(dx) + abs(dy)) / 4)
        return (0..<Int(steps.rounded(.up))).reduce(0) { sum, _ in sum + move(&walk, dx / steps.rounded(.up), dy / steps.rounded(.up), 0.08) }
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
        XCTAssertEqual((0..<40).reduce(0) { sum, _ in sum + move(&slow, -2, 0, 0.04) }, -8)
        let far = (0..<40).reduce(0) { sum, _ in sum + move(&fast, -2, 0, 0.004) }
        XCTAssertLessThanOrEqual(far, -17)
        XCTAssertGreaterThanOrEqual(far, -19)
    }

    /// What the finger does beyond the end is forgotten: on the way back the cursor comes along at once.
    func testTheWayBackBeginsAtOnce() {
        var walk = walk("one")
        XCTAssertEqual(slide(&walk, -200), -3)
        XCTAssertEqual(slide(&walk, 20), 2)
        XCTAssertEqual(slide(&walk, 200), 1)
        XCTAssertEqual(slide(&walk, -20), -2)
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
        XCTAssertEqual(slide(&walk, 0, -30), -4)
        XCTAssertEqual(slide(&walk, 300), 3)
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
    }

    /// The app tells one sentence. What else is needed is asked for, and only then.
    func testAsksForTheTextItNeeds() {
        var walk = CursorWalk(before: "two three", after: "", lineWidth: 1000, lineHeight: 20) { _ in 10 }
        for _ in 0..<10 { walk.slide(dx: -3, dy: 0, seconds: 0.09) }
        XCTAssertNil(walk.lacks())
        XCTAssertEqual(walk.follow(), -3)
        for _ in 0..<20 { walk.slide(dx: -4, dy: 0, seconds: 0.09) }
        XCTAssertEqual(walk.lacks(), .before)
        XCTAssertEqual(walk.goToStart(), -6)
        walk.prepend("One. ")
        XCTAssertNil(walk.lacks())
        XCTAssertEqual(walk.follow(), -2)
        XCTAssertEqual(String(walk.text[walk.cursor...]), ". two three")
    }

    func testALineUpNeedsWhatIsAboveAndKeepsTheColumn() {
        var walk = CursorWalk(before: "fghij", after: "", lineWidth: 1000, lineHeight: 20) { _ in 10 }
        for _ in 0..<5 { walk.slide(dx: 0, dy: -4, seconds: 0.09) }
        XCTAssertEqual(walk.lacks(), .before)
        _ = walk.goToStart()
        walk.prepend("\n")
        XCTAssertEqual(walk.lacks(), .before)
        _ = walk.goToStart()
        walk.prepend("abcdefgh")
        XCTAssertEqual(walk.lacks(), .before)
        walk.startIsKnown = true
        XCTAssertNil(walk.lacks())
        // From the end of the line above, where the app told about it.
        XCTAssertEqual(walk.follow(), -3)
        XCTAssertEqual(walk.cursor, 5)
    }
}
