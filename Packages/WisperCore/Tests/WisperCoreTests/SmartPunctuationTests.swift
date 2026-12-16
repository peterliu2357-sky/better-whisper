import XCTest
@testable import WisperCore

/// Every case was typed on the system keyboard first (bench/key-geometry/punct.py).
final class SmartPunctuationTests: XCTestCase {
    private func typed(_ keys: String, after before: String = "", _ punctuation: SmartPunctuation = .init(quotes: true, dashes: true)) -> String {
        var typing = Typing(), text = before
        for (index, key) in keys.enumerated() {
            let action: KeyAction = key == " " ? .space : .character(String(key))
            for edit in typing.tap(action, before: text, capitalization: .none, punctuation: punctuation, now: Date(timeIntervalSince1970: Double(index))) {
                switch edit {
                case .insert(let new): text += new
                case .delete(let count): text.removeLast(count)
                }
            }
        }
        return text
    }

    func testQuotesOpenAndClose() {
        for before in ["", "a ", "(", "[", "{", "<", "-", "a -", "a—", "–", "/", "a\n", "=", "@"] {
            XCTAssertEqual(typed("\"", after: before), before + "“")
            XCTAssertEqual(typed("'", after: before), before + "‘")
        }
        for before in ["a", "5", "a,", "a.", "a!", "“a", "我", "，", "👍", "*", "_", "#", "\"", "'", "a \"", "$", "&", "…", "a”"] {
            XCTAssertEqual(typed("\"", after: before), before + "”")
            XCTAssertEqual(typed("'", after: before), before + "’")
        }
        for (keys, text) in [("\"a\" ", "“a” "), ("'a' ", "‘a’ "), ("a'a ", "a’a "), ("(\"a\")", "(“a”)"), ("\"'a'\"", "“‘a’”"), ("\"a,\" a", "“a,” a"),
                             ("'90", "‘90"), ("a 'a", "a ‘a"), ("5'5\"", "5’5”"), ("\"\"", "“”"), ("''", "‘’"), ("a-\"a\"", "a-“a”")] {
            XCTAssertEqual(typed(keys), text)
        }
        XCTAssertEqual(typed("\"'", after: "a“"), "a“”’")
        XCTAssertEqual(typed("\"'", after: "(‘"), "(‘“‘")
    }

    func testHyphensBecomeDashes() {
        for (before, keys, text) in [
            ("", "--", "—"), ("a", "--", "a—"), ("a ", "--", "a —"), ("(", "--", "(—"), ("-", "--", "—-"), ("a-", "--", "a—-"), ("a–", "--", "a—-"), ("a —", "--", "a ——"),
            ("我", "--", "我—"), ("", "--a", "—a"), ("", "---", "—-"), ("", "----", "——"), ("", "-----", "——-"), ("", "a--a", "a—a"), ("", "a - a ", "a - a "), ("", "a -- a", "a — a"),
            ("5", "--", "5–"), ("", "5--6", "5–6"), ("5-", "-", "5–"), ("5", "---", "5—"), ("5", "----", "5—-"), ("5 ", "--", "5 —"), ("a5", "--", "a5–"), ("٥", "--", "٥–"), ("五", "--", "五—"),
            ("a-", "-", "a—"), ("a–", "-", "a—"), ("a—", "-", "a—-"),
        ] {
            XCTAssertEqual(typed(keys, after: before), text, "\(keys) after \(before)")
        }
    }

    func testThreeDotsBecomeAnEllipsis() {
        for (before, keys, text) in [("", "...", "…"), ("a", "...", "a…"), ("", "....", "…."), ("", "a... a", "a… a"), ("..", ".", "…"), (".", "..", "…"), ("5", "...", "5…"), ("a…", ".", "a…."), ("a ", "...", "a …")] {
            XCTAssertEqual(typed(keys, after: before), text, "\(keys) after \(before)")
        }
    }

    func testAFieldCanHaveNeither() {
        XCTAssertEqual(typed("\"a\" a'a--a...", .off), "\"a\" a'a--a...")
    }

    func testQuotesDoNotHideTheStartOfASentence() {
        for text in ["“", "a. “", "“a.” ", "(a!’ ", "a.\n‘"] { XCTAssertTrue(Typing.startsCapital(after: text, capitalization: .sentences), text) }
        for text in ["a “", "“a” ", "a, “", "“a.”", "a… "] { XCTAssertFalse(Typing.startsCapital(after: text, capitalization: .sentences), text) }
    }

    /// The curly apostrophe is an apostrophe: the letters come back after it.
    func testTheLettersComeBackAfterACurlyApostrophe() {
        var typing = Typing()
        _ = typing.tap(.layer(.numbers), before: "don", capitalization: .none, now: Date())
        XCTAssertEqual(typing.tap(.character("'"), before: "don", capitalization: .none, punctuation: .init(quotes: true, dashes: true), now: Date()), [.insert("’")])
        XCTAssertEqual(typing.layer, .letters)
    }
}
