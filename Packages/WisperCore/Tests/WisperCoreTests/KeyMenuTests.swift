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

    /// In an email address the full stop offers the endings, in a web address, where .com has a key, an ellipsis.
    func testTheFullStop() {
        XCTAssertEqual(menu("field-.", .email), menu("field-.com", .webAddress))
        XCTAssertEqual(menu("field-.", .webSearch), menu("field-.com", .webAddress))
        XCTAssertEqual(menu("field-.", .webAddress)!.rows, [[".", "\u{2026}"]])
        XCTAssertEqual(menu("field-.", .webAddress)!.first, .init(row: 0, column: 0))
    }

    private func accents(_ label: String, _ layer: KeyboardLayer = .letters, shift: ShiftState = .off) -> KeyMenu? {
        let key = KeyboardLayout.rows(layer: layer, shift: shift).joined().first { $0.label == label }!
        return KeyMenu.held(key, endings: WebEndings(region: nil, languages: []))
    }

    func testLettersOfferTheirAccents() {
        XCTAssertEqual(accents("e")!.rows, [["ë", "é", "e", "è", "ê", "ě", "ẽ", "ē", "ė", "ę"]])
        XCTAssertEqual(accents("a")!.rows.map(\.count), [6, 6])
        for letter in "qpfjxvbm" { XCTAssertNil(accents(String(letter)), String(letter)) }
    }

    /// Lifting without moving types the key itself.
    func testTheKeyItselfComesFirst() {
        for layer in [KeyboardLayer.letters, .numbers, .symbols] {
            for key in KeyboardLayout.rows(layer: layer, shift: .off).joined() {
                guard let menu = KeyMenu.held(key, endings: WebEndings(region: nil, languages: [])) else { continue }
                XCTAssertEqual(menu[menu.first], key.label)
                XCTAssertEqual(Set(menu.rows.joined()).count, menu.rows.joined().count, "\(key.label) offers something twice")
            }
        }
    }

    func testSignsOfferTheirRelatives() {
        XCTAssertEqual(accents("$", .numbers)!.rows.joined().joined(), "₽¥€$¢£₩")
        XCTAssertEqual(accents("0", .numbers)!.rows, [["°", "0"]])
        for sign in "123456789:;()@," { XCTAssertNil(accents(String(sign), .numbers), String(sign)) }
    }

    func testOtherKeysOfferNothing() {
        XCTAssertNil(menu("field-@", .email))
        XCTAssertNil(menu("space", .email))
    }
}
