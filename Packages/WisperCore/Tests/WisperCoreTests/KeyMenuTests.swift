import XCTest
@testable import WisperCore

final class KeyMenuTests: XCTestCase {
    private func menu(_ id: String, _ field: FieldKeys, region: String? = "US", languages: [String] = ["en-US"]) -> KeyMenu? {
        let key = KeyboardLayout.rows(layer: .letters, shift: .off, field: field)[3].first { $0.id == id }!
        return KeyMenu.held(key, endings: WebEndings(region: region, languages: languages))
    }

    func testComOffersTheOtherEndings() {
        let menu = menu("field-.com", .webAddress)!
        XCTAssertEqual(menu.rows, [[".us", ".edu", ".com", ".net", ".org"]])
        XCTAssertEqual(menu[menu.first], ".com")
    }

    /// As seen on the system keyboard in the US with a Chinese keyboard beside the English one.
    func testChineseAddsItsEndings() {
        let menu = menu("field-.com", .webAddress, languages: ["en-US", "zh-Hans"])!
        XCTAssertEqual(menu.rows, [[".台湾", ".香港", ".澳门", ".新加坡"], [".中国", ".sg", ".cn", ".us", ".org", ".edu", ".com", ".net"]])
        XCTAssertEqual(menu[menu.first], ".com")
    }

    func testTheRegionIsNotOfferedTwice() {
        XCTAssertEqual(menu("field-.com", .webAddress, region: "CN", languages: ["zh-Hans"])!.rows[1], [".中国", ".sg", ".cn", ".org", ".edu", ".com", ".net"])
        XCTAssertEqual(menu("field-.com", .webAddress, region: nil)!.rows, [[".edu", ".com", ".net", ".org"]])
    }

    /// BetterWisper declares English. A user who also types Chinese keeps the Chinese endings, and one who has only
    /// BetterWisper beside the English keyboard gets no more than before.
    func testOurOwnKeyboardSaysNothingAboutTheLanguages() {
        XCTAssertEqual(WebEndings.languages(ofKeyboards: ["en-US", "zh-Hans", "en-US"], own: "en-US"), ["zh-Hans", "en-US"])
        XCTAssertEqual(WebEndings.languages(ofKeyboards: ["zh-Hans", "en-US"], own: "en-US"), ["zh-Hans"])
        XCTAssertEqual(WebEndings.languages(ofKeyboards: ["en-US", "en-US"], own: "en-US"), ["en-US"])
        XCTAssertEqual(WebEndings.languages(ofKeyboards: ["en-US"], own: nil), ["en-US"])
        let withChinese = WebEndings(region: "US", languages: WebEndings.languages(ofKeyboards: ["en-US", "zh-Hans", "en-US"], own: "en-US"))
        XCTAssertEqual(withChinese, WebEndings(region: "US", languages: ["en-US", "zh-Hans"]))
        XCTAssertTrue(withChinese.near.contains(".cn"))
        // Only Apple's Chinese keyboard and ours: the endings are still Chinese, as when ours declared Chinese itself.
        XCTAssertTrue(WebEndings(region: "US", languages: WebEndings.languages(ofKeyboards: ["zh-Hans", "en-US"], own: "en-US")).near.contains(".cn"))
        XCTAssertFalse(WebEndings(region: "US", languages: WebEndings.languages(ofKeyboards: ["en-US", "en-US"], own: "en-US")).near.contains(".cn"))
    }

    /// In an email address the full stop offers the endings, in a web address, where .com has a key, an ellipsis.
    func testTheFullStop() {
        XCTAssertEqual(menu("field-.", .email), menu("field-.com", .webAddress))
        XCTAssertEqual(menu("field-.", .webSearch), menu("field-.com", .webAddress))
        XCTAssertEqual(menu("field-.", .webAddress)!.rows, [[".", "\u{2026}"]])
        XCTAssertEqual(menu("field-.", .webAddress)!.first, .init(row: 0, column: 0))
    }

    private func accents(_ label: String, _ layer: KeyboardLayer = .letters, shift: ShiftState = .off) -> KeyMenu? {
        let key = KeyboardLayout.rows(layer: layer, shift: shift).joined().first { $0.label == label }!
        return KeyMenu.held(key, shift: shift, endings: WebEndings(region: nil, languages: []))
    }

    func testLettersOfferTheirAccents() {
        XCTAssertEqual(accents("e")!.rows, [["ë", "é", "e", "è", "ê", "ě", "ẽ", "ē", "ė", "ę"]])
        XCTAssertEqual(accents("a")!.rows.map(\.count), [6, 6])
        for letter in "qpfjxvbm" { XCTAssertNil(accents(String(letter)), String(letter)) }
    }

    /// Lifting without moving types the key itself.
    func testTheKeyItselfComesFirst() {
        for (layer, shift) in [(KeyboardLayer.letters, ShiftState.off), (.letters, .once), (.letters, .locked), (.numbers, .off), (.symbols, .off)] {
            for key in KeyboardLayout.rows(layer: layer, shift: shift).joined() {
                guard let menu = KeyMenu.held(key, shift: shift, endings: WebEndings(region: nil, languages: [])) else { continue }
                XCTAssertEqual(menu[menu.first], key.label)
                XCTAssertEqual(Set(menu.rows.joined()).count, menu.rows.joined().count, "\(key.label) offers something twice")
            }
        }
    }

    func testCapitalsOfferCapitals() {
        XCTAssertEqual(accents("E", shift: .once)!.rows, [["Ë", "É", "E", "È", "Ê", "Ě", "Ẽ", "Ē", "Ė", "Ę"]])
        XCTAssertEqual(accents("I", shift: .locked)!.rows, [["Į", "İ", "Ī", "Ĩ", "Ï", "Í", "Ì", "I", "Î", "Ǐ"]])
        // Its accents are in another order than those of the small one.
        XCTAssertEqual(accents("s")!.rows.joined().joined(), "sßşșśš")
        XCTAssertEqual(accents("S", shift: .once)!.rows.joined().joined(), "SẞŚŠŞȘ")
        for key in KeyboardLayout.rows(layer: .letters, shift: .off).joined() where key.label.count == 1 {
            let small = accents(key.label), capital = accents(key.label.uppercased(), shift: .once)
            XCTAssertEqual(small?.rows.map(\.count), capital?.rows.map(\.count), key.label)
            XCTAssertEqual(small?.first, capital?.first, key.label)
            for choice in capital?.rows.joined() ?? [].joined() { XCTAssertEqual(choice, choice.uppercased(), "\(key.label) offers \(choice)") }
        }
    }

    /// After shift or delete the user is most likely changing something, so the menu of a letter comes later, until
    /// something is typed. Shift that is locked does not count, and signs are not affected.
    func testTheMenuComesLaterAfterShiftOrDelete() {
        let letter = KeyAction.character("e"), sign = KeyAction.character("$")
        var patience = MenuPatience()
        XCTAssertEqual(patience.delay(for: letter), 0.5)
        for correction in [KeyAction.shift, .delete] {
            patience.pressed(correction, shift: .once)
            XCTAssertEqual(patience.delay(for: letter), 1.5)
            XCTAssertEqual(patience.delay(for: sign), 0.5)
            patience.pressed(.layer(.numbers), shift: .once)
            XCTAssertEqual(patience.delay(for: letter), 1.5)
            patience.pressed(letter, shift: .off)
            XCTAssertEqual(patience.delay(for: letter), 0.5)
        }
        patience.pressed(.shift, shift: .once)
        patience.pressed(.shift, shift: .locked)
        XCTAssertEqual(patience.delay(for: letter), 0.5)
        patience.pressed(.shift, shift: .off)
        XCTAssertEqual(patience.delay(for: letter), 1.5)
        patience.pressed(.space, shift: .off)
        XCTAssertEqual(patience.delay(for: letter), 0.5)
    }

    /// As seen on the system keyboard, sideways and on the open phone.
    func testMenusThatReachTheSidesGoToAnEdge() {
        func edge(_ label: String, _ layer: KeyboardLayer = .letters) -> KeyMenu.Edge? {
            let row = KeyboardLayout.rows(layer: layer, shift: .off).first { $0.contains { $0.label == label } }!
            let column = row.firstIndex { $0.label == label }!
            return accents(label, layer)!.edge(before: column, after: row.count - 1 - column)
        }
        XCTAssertEqual(edge("e"), .right)
        XCTAssertEqual(edge("i"), .left)
        XCTAssertEqual(edge("$", .numbers), .right)
        // Nothing is offered on the side where these are the last key.
        XCTAssertNil(edge("\"", .numbers))
        XCTAssertNil(edge("-", .numbers))
        for letter in "wrty" { XCTAssertNil(edge(String(letter)), String(letter)) }
    }

    func testSignsOfferTheirRelatives() {
        XCTAssertEqual(accents("%", .symbols)!.rows, [["%", "‰"]])
        XCTAssertEqual(accents("=", .symbols)!.rows, [["≈", "≠", "="]])
        for sign in "[]{}#^*+_\\|~<>€£¥•," { XCTAssertNil(accents(String(sign), .symbols), String(sign)) }
        XCTAssertEqual(accents("$", .numbers)!.rows.joined().joined(), "₽¥€$¢£₩")
        XCTAssertEqual(accents("0", .numbers)!.rows, [["°", "0"]])
        for sign in "123456789:;()@," { XCTAssertNil(accents(String(sign), .numbers), String(sign)) }
    }

    func testOtherKeysOfferNothing() {
        XCTAssertNil(menu("field-@", .email))
        XCTAssertNil(menu("space", .email))
    }
}
