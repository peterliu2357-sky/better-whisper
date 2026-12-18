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
    /// What is after the cursor.
    private(set) var rest = ""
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
        model.textAfterCursor = { [unowned self] in rest.first?.isNewline == false ? rest.split(separator: "\n").first.map(String.init) : nil }
        model.moveCursor = { [unowned self] way in
            let all = text + rest, at = text.utf16.count + way
            let index = String.Index(utf16Offset: min(max(at, 0), all.utf16.count), in: all)
            (text, rest) = (String(all[..<index]), String(all[index...]))
        }
        model.characterWidth = { _ in 10 }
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

    /// Text that is there already.
    func type(_ text: String) {
        self.text = text
        model.fieldChanged()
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

    func move(_ id: String, to point: CGPoint) {
        guard let finger = down.first(where: { $0.id == id })?.finger else { return }
        finger.point = point
        keys.touchesMoved([finger], with: nil)
    }

    func wait(_ seconds: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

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

    func testHoldingSpaceMovesTheCursorAndTypesNoSpace() {
        let typist = Typist()
        typist.type("one two three")
        let space = typist.point("space")
        typist.press("space")
        typist.wait(0.6)
        for step in 1...20 {
            typist.move("space", to: CGPoint(x: space.x - CGFloat(step) * 2, y: space.y))
            typist.wait(0.04)
        }
        // Another finger means no key now.
        typist.roll(["a"])
        typist.lift("space")
        XCTAssertEqual(typist.text, "one two t")
        XCTAssertEqual(typist.rest, "hree")
        typist.roll(["a"])
        XCTAssertEqual(typist.text, "one two ta")
    }

    /// The dictionary is made ready a moment after the keyboard appears. A word that ends before that asks for it,
    /// and is corrected like any other.
    func testAWordThatEndsBeforeTheDictionaryIsReadyIsCorrected() {
        let typist = Typist()
        var asked = 0
        typist.model.correctorIsNeeded = {
            asked += 1
            typist.model.corrector = Corrector(words: phoneDictionary())
        }
        typist.type("")
        for character in "see teh end " { typist.roll([character == " " ? "space" : String(character)]) }
        XCTAssertEqual(typist.text, "See the end ")
        XCTAssertEqual(asked, 1)
    }


    func testMistakesAreCorrectedAsTheyAreTyped() {
        let typist = Typist()
        typist.model.corrector = Corrector(words: phoneDictionary())
        func type(_ text: String) -> String {
            typist.type("")
            for character in text { typist.roll([character == " " ? "space" : String(character)]) }
            return typist.text.replacingOccurrences(of: "\u{2019}", with: "'")
        }
        XCTAssertEqual(type("i thibk there is still sowmthing iff "), "I think there is still something off ")
        XCTAssertEqual(type("i juat type as usual and on proginal keyboad iw ont have issue like these "), "I just type as usual and on original keyboard I won't have issue like these ")
        // Typed right after the last one, without the pause after which the keys ask the app where a sentence begins.
        XCTAssertEqual(type("leta tey to match the original "), "let's try to match the original ")
        XCTAssertEqual(type("i think there is still soemthjng thats missing "), "I think there is still something that's missing ")
        for text in ["we use fastapi lol ", "ni hao wo xiang chi fan ", "come form work ", "my favourite colour "] {
            XCTAssertEqual(type(text).lowercased(), text)
        }

        // Delete only deletes, as on the system keyboard.
        XCTAssertEqual(type("see teh "), "see the ")
        typist.roll(["delete"])
        XCTAssertEqual(typist.text, "see the")
        // Typed again after that, it is meant, here and later.
        typist.roll(["delete", "delete", "delete", "t", "e", "h", "space", "t", "e", "h", "space"])
        XCTAssertEqual(typist.text, "see teh teh ")

        // Not where the app wants none.
        typist.model.fieldIsProse = false
        XCTAssertEqual(type("teh ").lowercased(), "teh ")
    }

    /// Deleting says nothing about corrections made before, except the one whose word it reaches into.
    func testADeleteElsewhereTeachesNothing() {
        let typist = Typist()
        typist.model.corrector = Corrector(words: phoneDictionary())
        var kept: Set<String> = []
        typist.model.wordsWereKept = { kept = $0 }
        func type(_ text: String) { for character in text { typist.roll([character == " " ? "space" : String(character)]) } }
        type("thibk ok ")
        XCTAssertEqual(typist.text, "Think ok ")
        // After another word.
        typist.roll(["delete", "space"])
        type("thibk ")
        XCTAssertEqual(typist.text, "Think ok think ")
        // Only the space after the corrected word.
        typist.roll(["delete", "space"])
        type("thibk ")
        XCTAssertEqual(typist.text, "Think ok think think ")
        XCTAssertEqual(kept, [])

        // Into the corrected word, and its end typed as before: it stays, and the next time too.
        type("a recieve ")
        XCTAssertEqual(typist.text, "Think ok think think a receive ")
        typist.roll(Array(repeating: "delete", count: 5))
        type("ieve recieve ")
        XCTAssertEqual(typist.text, "Think ok think think a recieve recieve ")
        XCTAssertEqual(kept, ["recieve"])
        // Into the corrected word, then another word, as on the system keyboard.
        type("wrold ")
        typist.roll(Array(repeating: "delete", count: 6))
        type("cat wrold wrold thibk ")
        XCTAssertEqual(typist.text, "Think ok think think a recieve recieve cat wrold wrold think ")
        XCTAssertEqual(kept, ["recieve", "wrold"])
    }

    /// The cursor goes on where the app tells only the sentence it is in.
    func testTheCursorGoesOnBeyondWhatTheAppTold() {
        let typist = Typist()
        typist.reported = { [unowned typist] in
            let end = typist.text.dropLast().lastIndex { ".".contains($0) }.map { typist.text.index(after: $0) }
            return String(typist.text[(end ?? typist.text.startIndex)...])
        }
        typist.type("One two. Three. Four")
        let space = typist.point("space")
        typist.press("space")
        typist.wait(0.6)
        for step in 1...40 {
            typist.move("space", to: CGPoint(x: space.x - CGFloat(step) * 3, y: space.y))
            typist.wait(0.04)
        }
        typist.lift("space")
        typist.wait(0.4)
        XCTAssertGreaterThan(typist.rest.count, 10)
        XCTAssertEqual(typist.text + typist.rest, "One two. Three. Four")
    }

    /// Between lines, also empty ones, and no further than the text goes.
    func testTheCursorGoesUpAndDownByLines() {
        let typist = Typist()
        // As a real field does: the line it is in and, at its beginning, the break before that.
        typist.reported = { [unowned typist] in
            let line = typist.text.split(separator: "\n", omittingEmptySubsequences: false).last.map(String.init) ?? ""
            return line.isEmpty && !typist.text.isEmpty ? "\n" : line
        }
        typist.type("abcdef\n\nab\nabcdef")
        let space = typist.point("space")
        typist.press("space")
        typist.wait(0.6)
        var at = space
        func go(_ dy: CGFloat) -> String {
            for _ in 1...10 {
                at.y += dy / 10
                typist.move("space", to: at)
                typist.wait(0.04)
            }
            typist.wait(0.5)
            return typist.text
        }
        XCTAssertEqual(go(-20), "abcdef\n\nab")
        XCTAssertEqual(go(-20), "abcdef\n")
        XCTAssertEqual(go(-20), "abcdef")
        XCTAssertEqual(go(-30), "abcdef")
        XCTAssertEqual(go(31), "abcdef\n")
        XCTAssertEqual(go(20), "abcdef\n\nab")
        XCTAssertEqual(go(20), "abcdef\n\nab\nabcdef")
        XCTAssertEqual(go(30), "abcdef\n\nab\nabcdef")
        typist.lift("space")
        XCTAssertEqual(typist.rest, "")
    }

    func testAFingerThatSlidesOffTheSpaceBarMovesNothing() {
        let typist = Typist()
        typist.type("one")
        let space = typist.point("space")
        typist.press("space")
        typist.move("space", to: CGPoint(x: space.x - 30, y: space.y))
        typist.wait(0.6)
        typist.move("space", to: CGPoint(x: space.x - 60, y: space.y))
        typist.lift("space")
        XCTAssertEqual(typist.text, "one ")
        XCTAssertEqual(typist.rest, "")
    }

    /// Some apps tell no more than the sentence the cursor is in, and after "okay? " only the space.
    func testHoldingDeleteGoesOnAcrossSentences() {
        let typist = Typist()
        typist.reported = { [unowned typist] in
            let end = typist.text.lastIndex { ".?!".contains($0) }.map { typist.text.index(after: $0) }
            return String(typist.text[(end ?? typist.text.startIndex)...])
        }
        typist.type("One two. Three four? Five six! Seven eight nine ten elev")
        typist.press("delete")
        RunLoop.main.run(until: Date() + 3.85)
        typist.lift("delete")
        // 21 characters, then four times two words.
        XCTAssertEqual(typist.text, "")
    }

    /// The app tells the text as it was a moment ago. Two words at a time must not take more than two for that.
    func testHoldingDeleteTakesWholeWordsWhereTheAppLagsBehind() {
        let typist = Typist()
        let words = "alpha bravo charlie delta echo"
        typist.type(words + " five six seven eight")
        var heard = typist.text
        typist.reported = { let last = heard; heard = typist.text; return last }
        typist.press("delete")
        RunLoop.main.run(until: Date() + 2.75)
        typist.lift("delete")
        // 21 characters one by one leave the words, and the first step of words takes two.
        XCTAssertEqual(typist.text, "alpha bravo charlie")
        RunLoop.main.run(until: Date() + 0.5)
        XCTAssertEqual(typist.text, "alpha bravo charlie", "It went on after the finger lifted")
    }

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

    /// Typing is only recorded where someone listens, with the place of the finger and the key the fixed grid has there.
    func testNothingIsRecordedInAFieldForSecrets() {
        for content in [UITextContentType.password, .newPassword, .oneTimeCode, .username, .creditCardNumber, .creditCardExpiration, .creditCardSecurityCode, .creditCardName] {
            XCTAssertTrue(SecretField.isOne(content: content, keyboard: .default, isSecure: false), content.rawValue)
        }
        for keyboard in [UIKeyboardType.numberPad, .phonePad, .decimalPad] {
            XCTAssertTrue(SecretField.isOne(content: nil, keyboard: keyboard, isSecure: false), "\(keyboard.rawValue)")
        }
        XCTAssertTrue(SecretField.isOne(content: nil, keyboard: nil, isSecure: true))
        for content in [nil, UITextContentType.name, .emailAddress, .URL, .addressCity] {
            XCTAssertFalse(SecretField.isOne(content: content, keyboard: .default, isSecure: false))
        }
        XCTAssertFalse(SecretField.isOne(content: nil, keyboard: nil, isSecure: nil))
    }

    func testAKeyTellsWhereItsFingerWas() throws {
        let typist = Typist()
        typist.type("th")
        var strokes: [KeyStroke] = []
        typist.roll(["e"])
        XCTAssertEqual(strokes, [])
        typist.keys.onStroke = { strokes.append($0) }
        typist.keys.prepareLayers()
        // Once the typing has paused, the keys go by what the app says is there.
        typist.wait(0.5)
        typist.type("th")
        let e = typist.point("e"), r = typist.point("r"), between = CGPoint(x: (e.x + r.x) / 2 + 3, y: e.y + 2)
        typist.press("e", at: between)
        typist.move("e", to: CGPoint(x: between.x - 10, y: between.y))
        typist.lift("e")
        typist.roll(["shift", "delete"])
        XCTAssertEqual(strokes.map(\.key), ["e", "shift", "delete"])
        XCTAssertEqual(strokes.map(\.grid), ["r", "shift", "delete"], "After th the e reaches into the r")
        let first = try XCTUnwrap(strokes.first)
        XCTAssertEqual(first.down.x, between.x - e.x, accuracy: 0.5)
        XCTAssertEqual(first.up.x, between.x - e.x - 10, accuracy: 0.5)
        XCTAssertNil(first.since)
        XCTAssertNotNil(strokes.last?.since)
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

    /// After two and a half seconds delete takes whole words, two about three times a second, for as long as it is held. Apps tell only the last part of their text.
    func testHoldingDeleteKeepsTakingWords() async throws {
        let typist = Typist()
        typist.model.insertText(String(repeating: "word ", count: 400))
        typist.reported = { [unowned typist] in String(typist.text.suffix(40)) }
        let full = typist.text.count
        typist.press("delete")
        try await Task.sleep(for: .seconds(5))
        typist.lift("delete")
        XCTAssertGreaterThan(full - typist.text.count, 85, "Held delete fell back to single characters")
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

    /// A thumb rolls as it lifts. The key is the one it landed on, unless the finger went well away from there.
    func testAFingerThatSlipsTypesTheKeyItLandedOn() {
        let typist = Typist()
        func slip(_ from: CGPoint, _ dx: CGFloat, _ dy: CGFloat) -> String {
            typist.type("x")
            typist.press("slip", at: from)
            for part in 1...4 { typist.move("slip", to: CGPoint(x: from.x + dx * CGFloat(part) / 4, y: from.y + dy * CGFloat(part) / 4)) }
            typist.lift("slip")
            // The slips before it may have ended a sentence.
            return typist.text.dropFirst().lowercased()
        }
        let g = typist.point("g"), h = typist.point("h"), border = (g.x + h.x) / 2, nearH = CGPoint(x: border - 12, y: g.y), nearG = CGPoint(x: border + 12, y: g.y)
        for far in [13, 16, 17.5] as [CGFloat] {
            XCTAssertEqual(slip(nearH, far, 0), "g", "\(far) points to the right")
            XCTAssertEqual(slip(nearG, -far, 0), "h", "\(far) points to the left")
        }
        for far in [18, 24] as [CGFloat] {
            XCTAssertEqual(slip(nearH, far, 0), "h", "\(far) points to the right")
            XCTAssertEqual(slip(nearG, -far, 0), "g", "\(far) points to the left")
        }
        // Across and down each count for themselves.
        XCTAssertEqual(slip(nearH, 17, 17), "g")
        // The space bar and the letters above it, both ways.
        let c = typist.point("c"), space = typist.point("space")
        XCTAssertEqual(slip(CGPoint(x: c.x, y: c.y + 14), 0, 16), "c")
        XCTAssertEqual(slip(CGPoint(x: c.x, y: c.y + 14), 0, 26), " ")
        XCTAssertEqual(slip(CGPoint(x: c.x, y: space.y - 20), 0, -16), " ")
        XCTAssertEqual(slip(CGPoint(x: c.x, y: space.y - 20), 0, -26), "c")
        // Delete and return are not slid onto.
        let m = typist.point("m")
        XCTAssertEqual(slip(m, 60, 0), "m")
    }

    /// Two thumbs, each rolling to the left as it lifts, while the next one is already coming down.
    func testThumbsThatRollAsTheyLiftTypeWhatTheyLandedOn() {
        let typist = Typist()
        typist.type("x")
        var before: String?
        for id in ["t", "h", "i", "n", "k", "space", "j", "u", "s", "t"] {
            let at = typist.point(id)
            typist.press(id, at: CGPoint(x: at.x - 14, y: at.y))
            if let before { typist.lift(before) }
            typist.move(id, to: CGPoint(x: at.x - 30, y: at.y))
            before = id
        }
        if let before { typist.lift(before) }
        XCTAssertEqual(typist.text, "xthink just")
    }

    /// What was typed moves the border between two keys a little, but only in text, and never to another key's middle.
    func testTheLikelierLetterReachesIntoItsNeighbour() {
        let typist = Typist()
        typist.keys.prepareLayers()
        func afterTH(_ offset: CGFloat) -> String {
            typist.model.fieldChanged()
            let e = typist.point("e"), r = typist.point("r")
            typist.roll(["space", "t", "h"])
            let point = CGPoint(x: (e.x + r.x) / 2 + offset, y: e.y - 5)
            typist.press("e", at: point); typist.lift("e")
            return String(typist.text.suffix(1))
        }
        XCTAssertEqual(afterTH(5), "e", "After \"th\" a tap just inside R means E")
        XCTAssertEqual(afterTH(9), "r", "E reaches too far into R")
        typist.model.fieldIsProse = false
        XCTAssertEqual(afterTH(5), "r", "Where the field wants no corrections the border must not move")
        XCTAssertEqual(afterTH(-5), "e")
    }

    func testHeldComOffersTheOtherEndings() {
        let typist = Typist()
        typist.model.capitalization = .none
        typist.model.fieldKeys = .webAddress
        typist.keys.endings = WebEndings(region: "US", languages: ["en-US"])
        typist.keys.layoutIfNeeded()
        let com = typist.point("field-.com")
        func hold(for seconds: TimeInterval, then x: CGFloat?) -> String {
            typist.type("")
            typist.press("field-.com")
            typist.wait(seconds)
            if let x { typist.move("field-.com", to: CGPoint(x: com.x + x, y: com.y - 56)) }
            typist.lift("field-.com")
            return typist.text
        }
        XCTAssertEqual(hold(for: 0, then: nil), ".com")
        XCTAssertEqual(hold(for: 0.7, then: nil), ".com")
        XCTAssertEqual(hold(for: 0.7, then: -300), ".us")
        // There is no room for .net to the right of the key, so the menu is further to the left, as on the system keyboard.
        XCTAssertEqual(hold(for: 0.7, then: -45), ".net")

        // A finger that comes down meanwhile does not lose what was chosen.
        typist.type("")
        typist.press("field-.com")
        typist.wait(0.7)
        typist.move("field-.com", to: CGPoint(x: com.x - 45, y: com.y - 56))
        typist.press("a"); typist.lift("field-.com"); typist.lift("a")
        XCTAssertEqual(typist.text, ".neta")
    }

    func testHeldLettersOfferTheirAccents() {
        let typist = Typist()
        typist.model.capitalization = .none
        typist.model.fieldChanged()
        func hold(_ id: String, for seconds: TimeInterval, then x: CGFloat? = nil) {
            let key = typist.point(id)
            typist.press(id)
            typist.wait(seconds)
            if let x { typist.move(id, to: CGPoint(x: key.x + x, y: key.y - 56)) }
            typist.lift(id)
        }
        hold("e", for: 0.7); hold("e", for: 0.7, then: 44); hold("e", for: 0.2, then: 0)
        XCTAssertEqual(typist.text, "eèe")

        // After shift it takes longer, and what is chosen is the one capital.
        typist.type("")
        // The model looks at the new text once the typing pauses.
        typist.wait(1)
        typist.roll(["shift"]); hold("e", for: 0.7, then: 8)
        XCTAssertEqual(typist.text, "E")
        typist.roll(["shift"]); hold("e", for: 1.7, then: 44); typist.roll(["e"])
        XCTAssertEqual(typist.text, "EÈe")

        // An apostrophe held and typed brings the letters back like any other.
        typist.type("")
        typist.roll(["layer-numbers"]); hold("'", for: 0.7)
        typist.roll(["t"])
        XCTAssertEqual(typist.text, "'t")
    }

    /// Going from a field to another one changes the bottom row, under the same letters.
    func testAnotherFieldAnotherBottomRow() {
        let typist = Typist()
        typist.model.capitalization = .none
        typist.keys.prepareLayers()
        for (field, ids, text) in [(FieldKeys.email, ["a", "field-@", "b", "field-."], "a@b."), (.posts, ["field-#", "a", "space"], "#a "), (.plain, ["a", "space"], "a ")] as [(FieldKeys, [String], String)] {
            typist.type("")
            typist.model.fieldKeys = field
            typist.keys.layoutIfNeeded()
            typist.roll(ids)
            XCTAssertEqual(typist.text, text)
        }
        XCTAssertEqual(typist.point("field-@"), .zero, "A key of the last field is still there")
    }

    /// The same two points on the digits are the digits that are there.
    func testDigitsStayWhereTheyAre() {
        let typist = Typist()
        typist.keys.prepareLayers()
        typist.roll(["t", "h"])
        typist.press("layer-numbers"); typist.lift("layer-numbers")
        typist.keys.layoutIfNeeded()
        let middle = (typist.point("3").x + typist.point("4").x) / 2, y = typist.point("3").y - 5
        typist.press("4", at: CGPoint(x: middle + 3, y: y)); typist.lift("4")
        typist.press("3", at: CGPoint(x: middle - 3, y: y)); typist.lift("3")
        XCTAssertEqual(typist.text, "Th43")
    }

    /// Choosing between two letters is part of every key that lands near a border, and may not be felt.
    func testChoosingTheLikelierLetterTakesNoTime() {
        let typist = Typist()
        typist.keys.prepareLayers()
        var times: [Double] = []
        for _ in 0..<10 {
            for id in "the quick brown fox jumps over the lazy dog ".map({ $0 == " " ? "space" : String($0) }) {
                var point = typist.point(id)
                if id != "space" { point.x += 20 }
                let began = CACurrentMediaTime()
                typist.press(id, at: point)
                typist.lift(id)
                typist.model.fieldChanged()
                typist.keys.layoutIfNeeded()
                times.append((CACurrentMediaTime() - began) * 1000)
            }
        }
        times.sort()
        print(String(format: "NEAR A BORDER median %.3f p95 %.3f max %.3f ms", times[times.count / 2], times[times.count * 95 / 100], times.last!))
        let began = CACurrentMediaTime()
        _ = KeyTargets()
        print(String(format: "READING THE WORDS %.1f ms", (CACurrentMediaTime() - began) * 1000))
        XCTAssertLessThan(times[times.count * 95 / 100], 2, "A key near a border keeps the main thread too long")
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
