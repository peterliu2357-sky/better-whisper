import XCTest
@testable import WisperCore

final class KeyboardLayoutTests: XCTestCase {
    private func labels(_ layer: KeyboardLayer, shift: ShiftState = .off) -> [[String]] {
        KeyboardLayout.rows(layer: layer, shift: shift).map { $0.map(\.label) }
    }

    func testLettersAreQwerty() {
        let rows = labels(.letters)
        XCTAssertEqual(rows[0].joined(), "qwertyuiop")
        XCTAssertEqual(rows[1].joined(), "asdfghjkl")
        XCTAssertEqual(rows[2], ["shift"] + "zxcvbnm".map(String.init) + ["delete"])
        XCTAssertEqual(rows[3], ["123", "space", "return"])
    }

    func testShiftShowsCapitals() {
        XCTAssertEqual(labels(.letters, shift: .once)[0].joined(), "QWERTYUIOP")
        XCTAssertEqual(labels(.letters, shift: .locked)[1].joined(), "ASDFGHJKL")
    }

    func testNumbersAndSymbolsFollowTheUSKeyboard() {
        let numbers = labels(.numbers)
        XCTAssertEqual(numbers[0].joined(), "1234567890")
        XCTAssertEqual(numbers[1].joined(), "-/:;()$&@\"")
        XCTAssertEqual(numbers[2], ["#+=", ".", ",", "?", "!", "'", "delete"])
        XCTAssertEqual(numbers[3], ["ABC", "space", "return"])
        let symbols = labels(.symbols)
        XCTAssertEqual(symbols[0].joined(), "[]{}#%^*+=")
        XCTAssertEqual(symbols[1].joined(), "_\\|~<>€£¥•")
        XCTAssertEqual(symbols[2].first, "123")
    }

    func testFieldsAddTheirKeys() {
        func bottom(_ field: FieldKeys, _ layer: KeyboardLayer = .letters) -> [String] {
            KeyboardLayout.rows(layer: layer, shift: .off, field: field)[3].map(\.label)
        }
        XCTAssertEqual(bottom(.webAddress), ["123", ".", "/", ".com", "return"])
        XCTAssertEqual(bottom(.email), ["123", "space", "@", ".", "return"])
        XCTAssertEqual(bottom(.posts), ["123", "space", "@", "#", "return"])
        XCTAssertEqual(bottom(.webSearch), ["123", "space", ".", "return"])
        for layer in [KeyboardLayer.numbers, .symbols] {
            for field in [FieldKeys.webAddress, .email, .posts] { XCTAssertEqual(bottom(field, layer), ["ABC", "space", "return"]) }
            XCTAssertEqual(bottom(.webSearch, layer), ["ABC", "space", ".", "return"])
        }
    }

    func testEveryKeyOfALayerHasItsOwnName() {
        for field in [FieldKeys.plain, .webAddress, .email, .posts, .webSearch] {
            for layer in [KeyboardLayer.letters, .numbers, .symbols] {
                let ids = KeyboardLayout.rows(layer: layer, shift: .off, field: field).flatMap { $0 }.map(\.id)
                XCTAssertEqual(Set(ids).count, ids.count, "\(field) \(layer): \(ids)")
            }
        }
    }

    func testRowsFitTheTenKeyGrid() {
        for layer in [KeyboardLayer.letters, .numbers, .symbols] {
            for row in KeyboardLayout.rows(layer: layer, shift: .off) {
                XCTAssertLessThanOrEqual(row.reduce(0) { $0 + $1.width }, 10.001, "\(layer): \(row.map(\.label))")
            }
        }
    }
}

final class TypingTests: XCTestCase {
    private var typing = Typing()
    private var text = ""
    private var now = Date(timeIntervalSince1970: 1_800_000_000)

    /// Taps a key the way the keyboard does: the edits go into `text`, a second passes.
    private func tap(_ action: KeyAction, after seconds: TimeInterval = 1, mode: Capitalization = .sentences) {
        now += seconds
        for edit in typing.tap(action, before: text, capitalization: mode, now: now) {
            switch edit {
            case .insert(let string): text += string
            case .delete(let count): text.removeLast(min(count, text.count))
            }
        }
    }

    private func type(_ string: String, mode: Capitalization = .sentences) {
        for character in string {
            tap(character == " " ? .space : .character(String(character).lowercased()), mode: mode)
        }
    }

    override func setUp() {
        typing = Typing()
        typing.textChanged(before: "", capitalization: .sentences)
        text = ""
    }

    func testASentenceStartsWithACapital() {
        XCTAssertEqual(typing.shift, .once)
        type("hello")
        XCTAssertEqual(text, "Hello")
        XCTAssertEqual(typing.shift, .off)
    }

    func testAfterAFullStopTheNextWordIsCapitalised() {
        type("hi")
        tap(.layer(.numbers)); tap(.character(".")); tap(.space)
        XCTAssertEqual(typing.layer, .letters, "Space after punctuation did not bring the letters back")
        type("there")
        XCTAssertEqual(text, "Hi. There")
    }

    func testNoCapitalInTheMiddleOfASentence() {
        type("one two")
        XCTAssertEqual(text, "One two")
    }

    func testShiftGivesOneCapital() {
        type("a ")
        tap(.shift)
        type("bc")
        XCTAssertEqual(text, "A Bc")
    }

    func testShiftTurnsAnAutomaticCapitalOff() {
        tap(.shift)
        type("x")
        XCTAssertEqual(text, "x")
    }

    func testDoubleTapOnShiftLocksCapitals() {
        type("a ")
        tap(.shift)
        tap(.shift, after: 0.2)
        XCTAssertEqual(typing.shift, .locked)
        type("ok ok")
        XCTAssertEqual(text, "A OK OK")
        tap(.shift)
        XCTAssertEqual(typing.shift, .off)
    }

    func testTwoSlowTapsOnShiftAreOnAndOff() {
        type("a ")
        tap(.shift)
        tap(.shift, after: 2)
        XCTAssertEqual(typing.shift, .off)
    }

    func testDoubleSpaceEndsTheSentence() {
        type("done")
        tap(.space)
        tap(.space, after: 0.3)
        XCTAssertEqual(text, "Done. ")
        XCTAssertEqual(typing.shift, .once)
    }

    func testDoubleSpaceAfterPunctuationStaysTwoSpaces() {
        type("a")
        tap(.layer(.numbers)); tap(.character("?"))
        tap(.space)
        tap(.space, after: 0.3)
        XCTAssertEqual(text, "A?  ")
    }

    func testTwoSlowSpacesStayTwoSpaces() {
        type("a")
        tap(.space)
        tap(.space, after: 3)
        XCTAssertEqual(text, "A  ")
    }

    func testDigitsAndSymbols() {
        tap(.layer(.numbers))
        tap(.character("4")); tap(.character("2"))
        XCTAssertEqual(typing.layer, .numbers, "A digit sent the keyboard back to letters")
        tap(.layer(.symbols)); tap(.character("%"))
        tap(.layer(.letters))
        XCTAssertEqual(text, "42%")
        XCTAssertEqual(typing.layer, .letters)
    }

    /// After which keys the letters are back, as measured key by key on the system keyboard.
    func testTheLettersComeBackWhereTheyDoOnTheSystemKeyboard() {
        let numbers = KeyAction.layer(.numbers), symbols = KeyAction.layer(.symbols), letters = KeyAction.layer(.letters)
        let five = KeyAction.character("5"), percent = KeyAction.character("%"), apostrophe = KeyAction.character("'")
        for key in "1234567890-/:;()$&@\".,?!" { check([numbers, .character(String(key))], .numbers) }
        for key in "[]{}#%^*+=_\\|~<>€£¥•" { check([numbers, symbols, .character(String(key))], .symbols) }
        check([numbers, apostrophe], .letters)
        check([numbers, five, apostrophe], .letters)
        // So do the other ones its menu offers, and nothing from other menus.
        for other in ["`", "\u{2018}", "\u{2019}"] { check([numbers, .text(other)], .letters) }
        check([numbers, .text("\u{2022}")], .numbers)
        check([numbers, symbols, apostrophe], .letters)
        // Space brings them back once something else was typed there.
        check([numbers, .space], .numbers)
        check([numbers, .space, .space], .numbers)
        check([numbers, five, .space], .letters)
        check([numbers, .space, five, .space], .letters)
        check([numbers, .returnKey, .space], .letters)
        check([numbers, .delete, .space], .letters)
        check([numbers, symbols, .space], .symbols)
        check([numbers, five, symbols, .space], .letters)
        check([numbers, symbols, percent, numbers, .space], .letters)
        check([numbers, symbols, numbers, .space], .letters)
        check([numbers, five, letters, numbers, .space], .numbers)
        // Return does not.
        check([numbers, .returnKey], .numbers)
        check([numbers, five, .returnKey], .numbers)
        check([numbers, .space, .returnKey], .numbers)
        check([numbers, symbols, .returnKey], .symbols)
        check([numbers, .delete], .numbers)
        // A field for numbers keeps them.
        for keys in [[apostrophe], [.space], [five, .space], [.returnKey], [five, .returnKey]] { check(keys, .numbers, from: .numbers) }
    }

    private func check(_ keys: [KeyAction], _ layer: KeyboardLayer, from start: KeyboardLayer = .letters, line: UInt = #line) {
        var typing = Typing(startingLayer: start), text = "ab"
        for (index, key) in keys.enumerated() {
            for edit in typing.tap(key, before: text, capitalization: .none, now: Date(timeIntervalSince1970: Double(index))) {
                switch edit {
                case .insert(let new): text += new
                case .delete(let count): text.removeLast(count)
                }
            }
        }
        XCTAssertEqual(typing.layer, layer, "after \(keys)", line: line)
    }

    func testDeleteRemovesOneCharacterAndBringsTheCapitalBack() {
        type("a")
        tap(.delete)
        XCTAssertEqual(text, "")
        XCTAssertEqual(typing.shift, .once)
    }

    func testCapitalisationFollowsTheField() {
        typing.textChanged(before: "", capitalization: .none)
        XCTAssertEqual(typing.shift, .off)
        type("a. b", mode: .none)
        XCTAssertFalse(text.contains("A") || text.contains("B"))

        typing = Typing(); text = ""
        typing.textChanged(before: "", capitalization: .words)
        type("ab cd", mode: .words)
        XCTAssertEqual(text, "Ab Cd")

        typing = Typing(); text = ""
        typing.textChanged(before: "", capitalization: .allCharacters)
        type("ab", mode: .allCharacters)
        XCTAssertEqual(text, "AB")
    }

    func testANewLineStartsWithACapital() {
        XCTAssertTrue(Typing.startsCapital(after: "Done\n", capitalization: .sentences))
        XCTAssertTrue(Typing.startsCapital(after: "Really?  ", capitalization: .sentences))
        XCTAssertFalse(Typing.startsCapital(after: "Really?", capitalization: .sentences))
        XCTAssertFalse(Typing.startsCapital(after: "e.g", capitalization: .sentences))
        XCTAssertTrue(Typing.startsCapital(after: nil, capitalization: .sentences))
    }

    func testCapsLockSurvivesTheFieldReportingItsText() {
        type("a ")
        tap(.shift); tap(.shift, after: 0.2)
        typing.textChanged(before: text, capitalization: .sentences)
        XCTAssertEqual(typing.shift, .locked)
    }

    func testAFieldForNumbersStartsOnTheNumbers() {
        XCTAssertEqual(Typing(startingLayer: .numbers).layer, .numbers)
    }
}
