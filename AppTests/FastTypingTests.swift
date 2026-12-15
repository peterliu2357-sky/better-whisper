import Combine
import UIKit
import WisperCore
import XCTest

/// A finger whose place and time the test decides.
private final class Finger: UITouch {
    var point: CGPoint
    init(_ point: CGPoint) { self.point = point }
    override func location(in view: UIView?) -> CGPoint { point }
    override var timestamp: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

/// The keys, the model behind them, and an app that is typed into.
@MainActor
private final class Typist {
    let model = KeyboardModel()
    let keys = KeysView()
    private(set) var text = ""
    /// What the app says is before the cursor. A real app is always a few keystrokes behind.
    var reported: () -> String? = { nil }
    private var down: [(id: String, finger: Finger)] = []
    private let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 452, height: 224))
    private var wiring: AnyObject?

    init() {
        reported = { [unowned self] in text }
        model.insertText = { [unowned self] in text += $0 }
        model.deleteBackward = { [unowned self] in if !text.isEmpty { text.removeLast() } }
        model.textBeforeCursor = { [unowned self] in reported() }
        keys.frame = window.bounds
        window.addSubview(keys)
        window.isHidden = false
        wiring = connect(keys, to: model)
        keys.onDeleteUp = { [unowned self] in model.deleteReleased() }
        model.fieldChanged()
        keys.layoutIfNeeded()
    }

    /// Where a key is now, as the user sees it.
    func point(_ id: String) -> CGPoint {
        let view = keys.subviews.first { $0.accessibilityIdentifier == "key-\(id)" && !$0.isHidden }
        return view.map { CGPoint(x: $0.frame.midX, y: $0.frame.midY) } ?? .zero
    }

    func press(_ id: String, at point: CGPoint? = nil) {
        let finger = Finger(point ?? self.point(id))
        down.append((id, finger))
        keys.touchesBegan([finger], with: nil)
    }

    func lift(_ id: String) {
        guard let index = down.firstIndex(where: { $0.id == id }) else { return }
        keys.touchesEnded([down.remove(at: index).finger], with: nil)
    }

    /// Two thumbs: each finger goes down before the one before it lifts.
    func roll(_ ids: [String], at points: [String: CGPoint] = [:]) {
        var before: String?
        for id in ids {
            press(id, at: points[id])
            if let before { lift(before) }
            before = id
        }
        if let before { lift(before) }
    }
}

@MainActor
final class FastTypingTests: XCTestCase {
    private let letters = "qwertyuiopasdfghjklzxcvbnm".map(String.init)

    func testOverlappingFingersTypeEveryKeyOnceInOrder() {
        let typist = Typist()
        var random = SystemRandomNumberGenerator()
        var ids: [String] = []
        for _ in 0..<2000 {
            // A space every so often, never two in a row: those make a full stop.
            if let last = ids.last, last != "space", Int.random(in: 0..<5, using: &random) == 0 { ids.append("space") } else { ids.append(letters.randomElement(using: &random)!) }
        }
        typist.roll(ids)
        let expected = ids.map { $0 == "space" ? " " : $0 }.joined()
        XCTAssertEqual(typist.text.lowercased(), expected)
        XCTAssertEqual(typist.text.dropFirst(), expected.dropFirst(), "Only the first letter is a capital")
    }

    /// Space brings the letters back. The finger that follows means the letter, even when the screen has not been drawn since.
    func testTheKeyUnderTheFingerIsTheOneShownNow() {
        let typist = Typist()
        let places = Dictionary(uniqueKeysWithValues: (letters + ["space", "layer-numbers"]).map { ($0, typist.point($0)) })
        typist.roll(["a", "space"], at: places)
        typist.press("layer-numbers"); typist.lift("layer-numbers")
        typist.keys.layoutIfNeeded()
        typist.roll(["5", "space"])
        typist.roll(["o", "r", "space"], at: places)
        XCTAssertEqual(typist.text, "A 5 or ")
    }

    func testAHeldKeySurvivesWhateverChangesMeanwhile() {
        let typist = Typist()
        typist.press("h")
        typist.model.returnKey = .send
        typist.model.returnIsEnabled = false
        typist.model.returnIsEnabled = true
        typist.model.fieldChanged()
        typist.lift("h")
        XCTAssertEqual(typist.text, "H")
        // Space goes down while the digit is still held, and lifts after the letters are back.
        typist.press("layer-numbers"); typist.lift("layer-numbers")
        typist.keys.layoutIfNeeded()
        typist.press("7")
        typist.model.fieldWantsNumbers = true
        typist.model.fieldWantsNumbers = false
        typist.lift("7")
        XCTAssertEqual(typist.text, "H7", "The keys changed under a held finger and its key was lost")
    }

    /// The app reports its text late. What the keys have typed since counts, not what the app still says.
    func testAnAppThatLagsBehindDoesNotChangeCapitalsOrFullStops() {
        let typist = Typist()
        var history = [""]
        typist.reported = { history.count > 3 ? history[history.count - 4] : "" }
        for id in ["h", "i", "space", "space", "y", "o", "u"] {
            typist.press(id)
            typist.lift(id)
            history.append(typist.text)
            typist.model.fieldChanged()
        }
        XCTAssertEqual(typist.text, "Hi. You")
    }

    /// The app reports the letter after shift was tapped. That report is no reason to take the shift back.
    func testAShiftTappedRightAfterALetterStays() async throws {
        let typist = Typist()
        typist.roll(["a", "b"])
        typist.press("shift"); typist.lift("shift")
        typist.model.fieldChanged()
        try await Task.sleep(for: .seconds(0.7))
        typist.model.fieldChanged()
        typist.roll(["c", "d"])
        XCTAssertEqual(typist.text, "AbCd")
    }

    /// Once the typing pauses the app's word counts again: the cursor may be somewhere else.
    func testAfterAPauseTheAppIsAskedAgain() async throws {
        let typist = Typist()
        typist.roll(["a", "b"])
        typist.reported = { "Done. " }
        typist.model.fieldChanged()
        try await Task.sleep(for: .seconds(0.7))
        typist.roll(["c"])
        XCTAssertEqual(typist.text, "AbC")
    }

    /// After two seconds delete takes whole words, for as long as it is held. Apps tell only the last part of their text.
    func testHoldingDeleteKeepsTakingWords() async throws {
        let typist = Typist()
        typist.model.insertText(String(repeating: "word ", count: 400))
        typist.reported = { [unowned typist] in String(typist.text.suffix(40)) }
        let full = typist.text.count
        typist.press("delete")
        try await Task.sleep(for: .seconds(5))
        typist.lift("delete")
        XCTAssertGreaterThan(full - typist.text.count, 110, "Held delete fell back to single characters")
    }

    func testDeletingBackToTheStartBringsTheCapitalBack() {
        let typist = Typist()
        typist.roll(["a", "delete", "b"])
        XCTAssertEqual(typist.text, "B")
    }

    /// Letters are not the dictation bar's business: typing them must not make it draw itself again.
    func testTypingDoesNotRedrawTheBar() {
        let typist = Typist()
        typist.roll(["a", "b"])
        var redraws = 0
        let watch = typist.model.objectWillChange.sink { redraws += 1 }
        typist.roll("the quick brown fox".map { $0 == " " ? "space" : String($0) })
        XCTAssertEqual(redraws, 0)
        watch.cancel()
    }

    func testAKeystrokeTakesAFractionOfAFrame() {
        let typist = Typist()
        var times: [Double] = []
        for _ in 0..<10 {
            for id in "the quick brown fox jumps over the lazy dog ".map({ $0 == " " ? "space" : String($0) }) {
                let began = CACurrentMediaTime()
                typist.press(id)
                typist.lift(id)
                typist.model.fieldChanged()
                typist.keys.layoutIfNeeded()
                times.append((CACurrentMediaTime() - began) * 1000)
            }
        }
        times.sort()
        print(String(format: "KEYSTROKE median %.3f p95 %.3f max %.3f ms", times[times.count / 2], times[times.count * 95 / 100], times.last!))
        XCTAssertLessThan(times[times.count * 95 / 100], 2, "A keystroke keeps the main thread too long")
    }
}
