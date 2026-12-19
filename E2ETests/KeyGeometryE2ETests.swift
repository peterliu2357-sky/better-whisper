import XCTest

/// Both keyboards side by side, read from the pixels of the screen: every key of every layer.
///
/// They measure the phone as it is held. A test cannot fold or turn the iPhone Duo, so the full run covers it
/// closed and upright, and the three other ways are set by hand: see scripts/e2e.sh.
final class KeyGeometryE2ETests: XCTestCase {
    private let host = XCUIApplication(bundleIdentifier: "com.peterliu.wisper.e2e.field")
    private var field: XCUIElement { host.textViews["keyboard-field"].firstMatch }

    override func setUp() {
        continueAfterFailure = true
        E2E.restartKeyboardProcess()
    }

    override func tearDown() { host.terminate() }

    func testEveryKeyIsDrawnWhereTheSystemKeyboardDrawsIt() throws {
        let system = try layers(of: "en_US"), ours = try layers(of: "com.peterliu.wisper.keyboard")
        for name in ["letters", "123", "#+="] {
            let (its, mine) = (try XCTUnwrap(system[name]), try XCTUnwrap(ours[name]))
            for row in 0..<3 {
                XCTAssertEqual(mine[row].count, its[row].count, "\(name), row \(row + 1): not as many keys")
                for (index, (a, b)) in zip(mine[row], its[row]).enumerated() { compare(a, b, "\(name), row \(row + 1), key \(index + 1)") }
            }
            // The system has the globe, emoji and dictation keys in its bottom row, so only the outer keys are the same.
            compare(try XCTUnwrap(mine[3].first), try XCTUnwrap(its[3].first), "\(name), the layer key")
            compare(try XCTUnwrap(mine[3].last), try XCTUnwrap(its[3].last), "\(name), return")
        }
    }

    /// Where one row ends and the next begins, 2 points to either side. Measured on the system keyboard with lines of
    /// taps: 4.5 and 0.5 points below the middle of the gap, and 6 above it at the space bar.
    func testRowsBeginWhereTheSystemKeyboardsDo() throws {
        let rows = try show("com.peterliu.wisper.keyboard")
        let g = rows[1][4], pitch = rows[1][5].midX - g.midX
        // Off the middle of G, T is above and V below.
        let x = g.midX - pitch / 4
        for (index, (offset, above, below)) in [(4.5, "t", "g"), (0.5, "g", "v"), (-6.0, "v", " ")].enumerated() {
            let border = (rows[index][2].maxY + rows[index + 1][index == 2 ? 1 : 2].minY) / 2 + offset
            for (y, expected) in [(border - 2, above), (border + 2, below)] {
                let before = field.stringValue
                try tap(CGPoint(x: x, y: y))
                XCTAssertEqual(String(field.stringValue.dropFirst(before.count)), expected, "Rows \(index + 1) and \(index + 2): \(y - border) points from the border")
            }
        }
    }

    /// After some letters the likelier next one reaches into its neighbours. How far each border moved on the system
    /// keyboard is in docs/evidence/key-geometry; here two points short of it and three beyond. The distance is from
    /// the middle between the two keys, positive to the right or down.
    func testBordersFollowTheTextAsTheSystemKeyboardsDo() throws {
        let rows = try show("com.peterliu.wisper.keyboard", assisted: true)
        let cases: [(left: Character, right: Character, after: String, border: Double)] = [
            ("e", "r", "th", 6), ("e", "r", "fo", -7.5), ("w", "e", "th", -7.5), ("w", "e", "ho", 7.5), ("u", "i", "q", 7.5), ("u", "i", "th", -7.5),
            ("y", "u", "q", -7.5), ("y", "u", "the", 7.5), ("g", "h", "t", -7.5), ("o", "p", "t", 7.5), ("o", "p", "hel", -7.5),
            ("a", "s", "th", 7.5), ("a", "s", "i", -7.5), ("n", "m", "a", 7.5), ("n", "m", "fro", -6),
        ]
        for (left, right, word, border) in cases {
            let (a, b) = (letter(left, rows), letter(right, rows))
            let inside = border - (border < 0 ? -2 : 2), outside = border + (border < 0 ? -3 : 3)
            for offset in [inside, outside] {
                let typed = try type(word, then: CGPoint(x: (a.midX + b.midX) / 2 + offset, y: a.midY), rows)
                XCTAssertEqual(typed, word + String(offset < border ? left : right), "\(left)|\(right) after \(word), \(offset) points from the middle")
            }
        }
        // Up and down: E takes some of D after "th", and D some of E after "an".
        let (e, d) = (letter("e", rows), letter("d", rows)), middle = (e.maxY + d.minY) / 2, x = (e.midX + d.midX) / 2
        XCTAssertEqual(try type("th", then: CGPoint(x: x, y: middle + 10), rows), "the")
        XCTAssertEqual(try type("an", then: CGPoint(x: x, y: middle - 5), rows), "and")
        // The middle of a key is that key, however unlikely: 14 points from it in every direction.
        for (word, unlikely) in [("th", "w"), ("th", "r"), ("th", "d"), ("q", "i"), ("q", "y"), ("an", "e"), ("hel", "o")] as [(String, Character)] {
            let key = letter(unlikely, rows)
            for (dx, dy) in [(-14.0, 0.0), (14, 0), (0, -14), (0, 14)] {
                XCTAssertEqual(try type(word, then: CGPoint(x: key.midX + dx, y: key.midY + dy), rows), word + String(unlikely), "\(dx), \(dy) points from the middle of \(unlikely)")
            }
        }
    }

    /// Where the app wants no corrections, and in addresses, nothing moves.
    func testBordersStayWhereTheFieldIsNotProse() throws {
        for (name, assisted, type) in [("no corrections", false, 0), ("web address", true, 3), ("email", true, 7)] {
            let rows = try show("com.peterliu.wisper.keyboard", assisted: assisted, type: type)
            let (e, r) = (letter("e", rows), letter("r", rows)), middle = (e.midX + r.midX) / 2
            XCTAssertEqual(try self.type("th", then: CGPoint(x: middle + 3, y: e.midY), rows), "thr", name)
            XCTAssertEqual(try self.type("th", then: CGPoint(x: middle - 3, y: e.midY), rows), "the", name)
        }
    }

    /// After which keys of the 123 and #+= pages the letters are back: both keyboards type the same.
    func testTheLettersComeBackAfterTheSameKeysAsOnTheSystemKeyboard() throws {
        // 1 is the key that changes between 123 and the letters, 2 the one that changes between 123 and #+=.
        let cases: [(String, [String])] = [
            ("an apostrophe", ["1", "'"]), ("a digit", ["1", "5"]), ("a comma", ["1", ","]), ("a question mark", ["1", "?"]),
            ("space first", ["1", " "]), ("a digit and space", ["1", "5", " "]), ("two spaces", ["1", " ", " "]), ("return", ["1", "return"]),
            ("a digit and return", ["1", "5", "return"]), ("return and space", ["1", "return", " "]), ("delete and space", ["1", "delete", " "]),
            ("#+=, space first", ["1", "2", " "]), ("#+=, an apostrophe", ["1", "2", "'"]), ("a digit, #+= and space", ["1", "5", "2", " "]),
        ]
        var typed: [[String]] = []
        for keyboard in ["en_US", "com.peterliu.wisper.keyboard"] {
            let rows = try show(keyboard, text: "ab")
            typed.append(try cases.map { _, keys in
                let before = field.stringValue
                try play((keys + ["t"]).map { point($0, rows) })
                let after = field.stringValue
                // T, 5 and # share a place, so the last character says which page is up.
                if after.last != "t" { try play([point("1", rows)]) }
                return String(after.dropFirst(after.commonPrefix(with: before).count))
            })
        }
        for (index, (name, _)) in cases.enumerated() { XCTAssertEqual(typed[1][index], typed[0][index], "After \(name)") }
        E2E.note("pages, system: \(typed[0])")
        E2E.note("pages, ours: \(typed[1])")
    }

    /// What a pressed key looks like, and the letter that pops up above it, on both keyboards, light and dark.
    func testPressedKeysLookAsOnTheSystemKeyboard() throws {
        for dark in [false, true] {
            // A dark pop-up lets what is behind it through, so there only the one in the middle of the keys is plain.
            let letters = dark ? ["g"] : ["g", "a", "v", "m", "q", "p"]
            var looks: [[String: Look]] = []
            for keyboard in ["en_US", "com.peterliu.wisper.keyboard"] {
                // The places come from a light keyboard: only there are the keys white.
                let rows = try show(keyboard, text: "ab")
                if dark { try reopen(dark: true) }
                var look: [String: Look] = [:]
                for (page, keys) in [("", letters + [" ", "delete", "return", "shift", "shift again", "1"]), ("123 ", ["5", ".", "2"])] {
                    for key in keys {
                        let place = key.hasPrefix("shift") ? CGPoint(x: rows[2][0].midX, y: rows[2][0].midY) : point(key, rows)
                        let pixels = try hold(place, "\(keyboard.hasPrefix("com") ? "ours" : "system")-\(dark ? "dark" : "light")-\(Self.names[key] ?? key)"), box = self.box(of: key, rows)
                        let popsUp = key.count == 1 && !" 12".contains(key) && (!dark || key == "g")
                        look[page + key] = Look(key: pixels.colour(CGPoint(x: box.minX + 5, y: box.maxY - 9)),
                                                bubble: popsUp ? pixels.patch(around: CGPoint(x: place.x - 8, y: box.minY - 8), within: dark ? 8 : 2) : nil,
                                                letter: nil)
                        if let bubble = look[page + key]?.bubble { look[page + key]?.letter = pixels.mark(in: bubble) }
                    }
                }
                looks.append(look)
            }
            for (name, its) in looks[0].sorted(by: { $0.key < $1.key }) {
                let mine = try XCTUnwrap(looks[1][name]), what = "\(held) \(dark ? "dark" : "light"), \(name == " " ? "space" : name)"
                E2E.note("pressed, \(what): system \(its)")
                E2E.note("pressed, \(what): ours \(mine)")
                for (a, b) in zip(mine.key, its.key) { XCTAssertEqual(Double(a), Double(b), accuracy: 6, "\(what): the colour is \(mine.key), not \(its.key)") }
                guard let bubble = its.bubble else { continue }
                let ours = try XCTUnwrap(mine.bubble, "\(what): nothing pops up")
                for (side, a, b) in [("left", ours.minX, bubble.minX), ("right", ours.maxX, bubble.maxX), ("top", ours.minY, bubble.minY), ("bottom", ours.maxY, bubble.maxY)] {
                    // The row behind shines through a dark pop-up, so its colour does not reach to the top everywhere.
                    if dark, side == "top" { continue }
                    // iOS does not let other keyboards draw to the very edge of the screen, nor above themselves.
                    let isCutOff = ["q", "p"].contains(name) && side != "bottom" || name == "123 5" && side == "top"
                    XCTAssertEqual(a, b, accuracy: isCutOff ? 8 : 1.2, "\(what): \(side) of the pop-up")
                }
                if dark { continue }
                guard let letter = its.letter, let our = mine.letter else { XCTFail("\(what): no letter in the pop-up"); continue }
                XCTAssertEqual(our.height, letter.height, accuracy: 1.2, "\(what): height of the letter in the pop-up")
                XCTAssertEqual(ours.maxY - our.midY, bubble.maxY - letter.midY, accuracy: 1.2, "\(what): how high the letter sits in the pop-up")
            }
        }
    }

    /// What is drawn on every key of every page, letters small and capital: its place, its size and how heavy it is.
    func testWhatIsOnTheKeysLooksAsOnTheSystemKeyboard() throws {
        let names = ["small": ["qwertyuiop", "asdfghjkl", "^zxcvbnm<", "1>"], "capital": ["QWERTYUIOP", "ASDFGHJKL", "^ZXCVBNM<", "1>"],
                     "123": ["1234567890", "-/:;()$&@\"", "#.,?!'<", "a>"], "#+=": ["[]{}#%^*+=", "_\\|~<>€£¥•", "1.,?!'<", "a>"]]
        // The places come from the light keyboard: only there are the keys white.
        var places: [String: [CGRect]] = [:]
        for dark in [false, true] {
            var pages: [[String: [(box: CGRect, mark: CGRect?, ink: Double)]]] = []
            for keyboard in ["en_US", "com.peterliu.wisper.keyboard"] {
                let rows = try show(keyboard, text: "ab")
                if dark { try reopen(dark: true) }
                var page: [String: [(box: CGRect, mark: CGRect?, ink: Double)]] = [:]
                let shift = CGPoint(x: rows[2][0].midX, y: rows[2][0].midY), layer = CGPoint(x: rows[3][0].midX, y: rows[3][0].midY)
                for (name, steps) in [("small", []), ("capital", [shift]), ("123", [layer]), ("#+=", [shift])] {
                    for step in steps { try tap(step); Thread.sleep(forTimeInterval: 0.4) }
                    let shot = XCUIScreen.screens[display.index].screenshot(), file = name == "#+=" ? "symbols" : name
                    try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(E2E.directory)/labels-\(keyboard.hasPrefix("com") ? "ours" : "system")-\(dark ? "dark" : "light")-\(file).png"))
                    let pixels = try XCTUnwrap(Pixels(shot.image, upsideDown: isUpsideDown))
                    if !dark {
                        // The system has the globe, emoji and dictation keys in its bottom row, so only the outer keys are the same.
                        let boxes = pixels.keyRows()
                        XCTAssertEqual(boxes.count, 4, "\(keyboard) \(name): rows that can be read")
                        places[keyboard + name] = boxes.prefix(3).flatMap { $0 } + [boxes.last?.first, boxes.last?.last].compactMap { $0 }
                    }
                    page[name] = try XCTUnwrap(places[keyboard + name]).map { box in
                        let (mark, ink) = pixels.drawing(on: box)
                        return (box, mark, ink)
                    }
                }
                pages.append(page)
            }
            for (name, rows) in names {
                let its = try XCTUnwrap(pages[0][name]), mine = try XCTUnwrap(pages[1][name]), keys = Array(rows.joined())
                XCTAssertEqual(its.count, keys.count, "\(name): the system's keys"); XCTAssertEqual(mine.count, keys.count, "\(name): our keys")
                for (key, (a, b)) in zip(keys, zip(mine, its)) {
                    let what = "\(held) \(dark ? "dark" : "light"), \(name) \(key)"
                    guard let our = a.mark, let their = b.mark else {
                        XCTAssertEqual(a.mark == nil, b.mark == nil, "\(what): only one keyboard draws something")
                        continue
                    }
                    let x = (our.midX - a.box.midX) - (their.midX - b.box.midX), y = our.midY - their.midY
                    E2E.note(String(format: "label, \(what): system %.1fx%.1f ink %.1f, ours %.1fx%.1f ink %.1f, off by %.1f %.1f", their.width, their.height, b.ink, our.width, our.height, a.ink, x, y))
                    // The system keyboard uses a cut of the font that apps cannot ask for. These are the most different.
                    let isDifferent = "M/\\".contains(key) || name == "123" && key == "#"
                    XCTAssertEqual(our.width, their.width, accuracy: isDifferent ? 1.8 : 1.4, "\(what): width")
                    XCTAssertEqual(our.height, their.height, accuracy: isDifferent ? 1.8 : 1.1, "\(what): height")
                    XCTAssertEqual(x, 0, accuracy: 1.2, "\(what): too far to the right by")
                    XCTAssertEqual(y, 0, accuracy: 0.9, "\(what): too low by")
                    // One pixel more or less is a sixth of a line this thin.
                    XCTAssertEqual(a.ink / b.ink, 1, accuracy: "_-".contains(key) ? 0.25 : 0.15, "\(what): how heavy it is")
                }
            }
        }
    }

    private static let names = [" ": "space", "1": "123", "2": "symbols", ".": "period"]

    private struct Look: CustomStringConvertible {
        var key: [Int], bubble: CGRect?, letter: CGRect?
        var description: String {
            func text(_ box: CGRect?) -> String { box.map { String(format: "%.1f %.1f %.1fx%.1f", $0.minX, $0.minY, $0.width, $0.height) } ?? "-" }
            return "key \(key) pop-up \(text(bubble)) letter \(text(letter))"
        }
    }

    /// The same field with the keyboard in another look.
    private func reopen(dark: Bool) throws {
        host.terminate()
        host.launchEnvironment["FIELD_DARK"] = dark ? "1" : "0"
        host.launch()
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
    }

    private func box(of key: String, _ rows: [[CGRect]]) -> CGRect {
        switch key {
        case "shift", "shift again", "2": return rows[2].first!
        case "1": return rows[3].first!
        case "delete": return rows[2].last!
        case "return": return rows[3].last!
        case " ": return rows[3].max { $0.width < $1.width }!
        case "5": return rows[0][4]
        case ".":
            let middle = point(key, rows), half = (rows[2][7].maxX - rows[2][1].minX) / 10 - 4
            return CGRect(x: middle.x - half, y: rows[2][1].minY, width: half * 2, height: rows[2][1].height)
        case ",", "?", "!", "'":
            let middle = point(key, rows)
            return box(of: ".", rows).offsetBy(dx: middle.x - point(".", rows).x, dy: 0)
        case "-", "/", "$", "&", "\"":
            let middle = point(key, rows), like = rows[0][0]
            return CGRect(x: middle.x - like.width / 2, y: rows[1][0].minY, width: like.width, height: like.height)
        default: return letter(Character(key), rows)
        }
    }

    /// Curly quotes, dashes and the ellipsis: both keyboards make the same of the same keys, and nothing where the app
    /// or the kind of field wants plain ones.
    func testQuotesAndDashesComeOutAsOnTheSystemKeyboard() throws {
        let cases = ["\"a\" 'a' ", "a'a (\"a\") ", "\"'a'\" ", "a--a 5--5 ", "a -- a--- ", "a... a.... ", "\"a,\" a-\"a\" "]
        for (name, smart, type) in [("a plain field", true, 0), ("smart punctuation off", false, 0), ("a web address", true, 3), ("email", true, 7), ("a field for posts", true, 9)] {
            var typed: [String] = []
            for keyboard in ["en_US", "com.peterliu.wisper.keyboard"] {
                let rows = try show(keyboard, type: type, smart: smart)
                let before = field.stringValue
                for text in type == 0 ? cases : ["\"a'a--a..."] {
                    var keys: [String] = [], numbers = false
                    for character in text.map(String.init) {
                        let isNumbers = character != " " && character != "a"
                        if character != " ", isNumbers != numbers { keys.append("1"); numbers = isNumbers }
                        keys.append(character)
                        if character == " " || character == "'" { numbers = false }
                    }
                    try play(keys.map { point($0, rows) })
                }
                typed.append(String(field.stringValue.dropFirst(before.count)))
            }
            E2E.note("punctuation in \(name): system \(typed[0]) ours \(typed[1])")
            XCTAssertEqual(typed[1], typed[0], "In \(name)")
            XCTAssertEqual(typed[0].contains("—"), smart && type != 3 && type != 7, "The system keyboard did not do what was measured in \(name): \(typed[0])")
        }
    }

    /// Fields for web addresses, email, posts and web search have keys of their own beside the space bar: at the same
    /// places, with the same on them, and they type the same. Only a search has them on the other pages too.
    func testFieldsHaveTheKeysOfTheSystemKeyboard() throws {
        for (name, type, count) in [("web address", 3, 3), ("email", 7, 2), ("posts", 9, 2), ("web search", 10, 1), ("English letters alone", 1, 0)] {
            var typed: [[String]] = [[], []], system: [[CGRect]] = []
            var drawn: [[[(box: CGRect, mark: CGRect?, ink: Double)]]] = [[], []]
            for (index, keyboard) in ["en_US", "com.peterliu.wisper.keyboard"].enumerated() {
                var rows = try show(keyboard, type: type)
                for (number, page) in ["letters", "123", "symbols"].enumerated() {
                    if number > 0 {
                        try tap(point(number == 1 ? "1" : "2", rows))
                        rows = try read("\(index == 0 ? "system" : "ours")-\(name)-\(page)")
                    }
                    let last = rows[3].count - 1, extra = number == 0 || type == 10 ? count : 0
                    // A search has a blue return key, which is not read. Left of it is our full stop, and the system has its
                    // dictation key there and the full stop before it.
                    let keys = type == 10 ? [rows[3][index == 0 ? last - 1 : last], .zero] : Array(rows[3][(last - extra)...last])
                    if index == 0 { system.append(keys) }
                    let shot = XCUIScreen.screens[display.index].screenshot(), pixels = try XCTUnwrap(Pixels(shot.image, upsideDown: isUpsideDown))
                    drawn[index].append(keys.map { key in
                        if key == .zero { return (key, nil, 0) }
                        let (mark, ink) = pixels.drawing(on: key)
                        return (key, mark, ink)
                    })
                    // Each is tapped where the system keyboard draws it, without return.
                    let before = field.stringValue
                    for key in system[number].dropLast() { try tap(CGPoint(x: key.midX, y: key.midY)) }
                    typed[index].append(String(field.stringValue.dropFirst(before.count)))
                }
            }
            E2E.note("\(held) \(name): \(typed[0])")
            XCTAssertEqual(typed[1], typed[0], "\(name): not the same text")
            for page in 0..<3 {
                guard drawn[0][page].count == drawn[1][page].count else { XCTFail("\(name), page \(page + 1): not as many keys"); continue }
                for (index, (its, mine)) in zip(drawn[0][page], drawn[1][page]).enumerated() {
                    let place = "\(name), page \(page + 1), key \(index + 1)", isReturn = index == drawn[0][page].count - 1
                    if type == 3, index == 0, !isReturn {
                        // It also takes the place of the globe and emoji keys...
                        XCTAssertEqual(mine.box.maxX, its.box.maxX, accuracy: 0.7, place)
                    } else if type == 10, !isReturn {
                        // ...and this one that of dictation.
                        XCTAssertEqual(mine.box.minX, its.box.minX, accuracy: 0.7, place)
                    } else {
                        compare(mine.box, its.box, place)
                    }
                    guard let our = mine.mark, let their = its.mark, !isReturn else { continue }
                    let x = (our.midX - mine.box.midX) - (their.midX - its.box.midX), y = our.midY - their.midY
                    E2E.note(String(format: "label, \(held) \(place): system %.1fx%.1f ink %.1f, ours %.1fx%.1f ink %.1f, off by %.1f %.1f", their.width, their.height, its.ink, our.width, our.height, mine.ink, x, y))
                    XCTAssertEqual(our.width, their.width, accuracy: 1.8, "\(place): width of the label")
                    XCTAssertEqual(our.height, their.height, accuracy: 1.1, "\(place): height of the label")
                    XCTAssertEqual(x, 0, accuracy: 1.2, "\(place): the label is too far to the right by")
                    XCTAssertEqual(y, 0, accuracy: 0.9, "\(place): the label is too low by")
                }
            }
        }
    }

    /// Fields that take the letters of English alone have our keyboard too, when it is the one in use, and it types there.
    func testFieldsForEnglishLettersAloneGetOurKeyboard() throws {
        for (name, type) in [("web address", 3), ("email", 7), ("English letters alone", 1)] {
            // In use it is once it was shown in a field for anything.
            _ = try show("com.peterliu.wisper.keyboard")
            host.terminate()
            host.launchEnvironment = ["FIELD_KEYBOARD": "the last one", "FIELD_TYPE": "\(type)"]
            host.launch()
            XCTAssertTrue(field.waitForExistence(timeout: 10), "The test field did not open")
            Thread.sleep(forTimeInterval: 2)
            guard E2E.keyboard.buttons["expand-button"].firstMatch.waitForExistence(timeout: 6) else { XCTFail("\(name): another keyboard came up in place of BetterWisper's"); continue }
            let rows = try read("ours-\(name)")
            for key in ["g", "o"] { try tap(point(key, rows)) }
            Thread.sleep(forTimeInterval: 0.5)
            XCTAssertEqual(field.stringValue.lowercased(), "go", name)
        }
    }

    /// When our keyboard's process ends while it is on screen, the system puts one of its own there. It is the English
    /// one, on which what is typed stays what it is.
    func testTheEnglishKeyboardStandsInWhenOursIsGone() throws {
        let rows = try show("com.peterliu.wisper.keyboard", asked: false)
        E2E.restartKeyboardProcess()
        Thread.sleep(forTimeInterval: 5)
        XCTAssertFalse(E2E.keyboard.buttons["expand-button"].firstMatch.exists, "BetterWisper's keyboard is still there, so this shows nothing")
        // The keys of both are in the same places. Pinyin would make a character of this, or wait for one to be chosen.
        for key in ["n", "i", " ", "h", "a", "o", " "] { try tap(point(key, rows)) }
        Thread.sleep(forTimeInterval: 0.8)
        let text = field.stringValue.lowercased()
        XCTAssertTrue(text.hasSuffix("ni hao "), "Typed on what stands in: \(text)")
    }

    /// What held keys offer, and which of it a finger chooses: the same on both keyboards, wherever the finger goes.
    func testHeldFieldKeysOfferWhatTheSystemKeyboardOffers() throws {
        // The field, the key counted from the right, and where the finger slides: in keys of the first row.
        let cases: [(String, Int, Int, CGVector?)] = [
            (".com", 3, 1, nil), (".com to its left", 3, 1, CGVector(dx: -1.3, dy: -1)), (".com further to the left", 3, 1, CGVector(dx: -2.4, dy: -1)),
            (".com far to the left", 3, 1, CGVector(dx: -4, dy: -1)),
            (".com to the right", 3, 1, CGVector(dx: 1.6, dy: -1)), (".com to the upper row", 3, 1, CGVector(dx: -2.5, dy: -2.2)),
            (". of an address", 3, 3, nil), (". to its right", 3, 3, CGVector(dx: 1.8, dy: -1)),
            (". of email", 7, 1, nil), (". of email to the left", 7, 1, CGVector(dx: -2.5, dy: -1)), ("@ of email", 7, 2, nil),
            ("# of posts", 9, 1, nil), (". of a search", 10, 1, nil),
        ]
        var typed: [[String]] = []
        var targets: [CGPoint] = []
        for keyboard in ["en_US", "com.peterliu.wisper.keyboard"] {
            typed.append(try cases.enumerated().map { index, one in
                let (name, type, fromTheRight, slide) = one
                let rows = try show(keyboard, type: type)
                let pitch = rows[0][1].midX - rows[0][0].midX, row = rows[1][0].midY - rows[0][0].midY
                // Both are touched where the system keyboard has the key.
                if !keyboard.hasPrefix("com") { let key = rows[3][rows[3].count - 1 - fromTheRight]; targets.append(CGPoint(x: key.midX, y: key.midY)) }
                let start = targets[index], end = slide.map { CGPoint(x: start.x + $0.dx * pitch, y: start.y + $0.dy * row) }
                let before = field.stringValue
                _ = try hold(start, "\(keyboard.hasPrefix("com") ? "ours" : "system")-\(name)", for: 0.8, then: end)
                return "\(name): " + field.stringValue.dropFirst(before.count)
            })
        }
        E2E.note("\(held) held keys: \(typed[0])")
        for (its, mine) in zip(typed[0], typed[1]) { XCTAssertEqual(mine, its) }
    }

    /// Every key that has a menu, held: the key itself without moving, and what is under the finger at both ends of the
    /// menu and in its upper row. Both keyboards are touched at the same points.
    func testHeldKeysOfferTheAccentsOfTheSystemKeyboard() throws {
        // The rows of each menu, as many as they have, and the place of the key itself in the lowest.
        let letters: [(String, [Int], Int)] = [
            ("w", [2], 0), ("e", [10], 2), ("r", [2], 0), ("t", [4], 0), ("y", [4], 3), ("u", [11], 7), ("i", [10], 7), ("o", [11], 9), ("a", [6, 6], 0),
            ("s", [6], 0), ("d", [3], 0), ("g", [3], 0), ("h", [2], 0), ("k", [2], 1), ("l", [4], 3), ("z", [4], 0), ("c", [5], 0), ("n", [5], 4), ("q", [1], 0), ("m", [1], 0),
        ]
        let signs: [(String, [Int], Int)] = [("-", [4], 0), ("/", [2], 0), ("$", [7], 3), ("&", [2], 0), ("\"", [6], 5), (".", [2], 0), ("?", [2], 0), ("!", [2], 0), ("'", [4], 3)]
        var typed: [[String]] = [[], []]
        for (index, keyboard) in ["en_US", "com.peterliu.wisper.keyboard"].enumerated() {
            for (page, menus) in [("letters", letters), ("123", signs)] {
                let rows = try show(keyboard)
                if page == "123" { try tap(point("1", rows)) }
                for (key, counts, place) in menus {
                    let wide = box(of: key, rows).width, middle = point(key, rows), row = rows[1][0].midY - rows[0][0].midY
                    // A menu is narrowed where it would go beyond the sides, which sideways are a little outside the keys.
                    let isInset = rows[0][0].minX > 30
                    let sides = isInset ? (left: rows[0].first!.minX - 5.5, right: rows[0].last!.maxX + 5.5) : (left: 0, right: Double(display.size.width))
                    let apart = wide > (rows[0][1].midX - rows[0][0].midX) ? wide + 4 : choicesApart(rows)
                    let pitch = min(apart, (sides.right - sides.left - 20) / Double(counts.max()!)), all = pitch * Double(counts.max()!) + 20
                    var left = min(max(middle.x - 10 - pitch * (Double(place) + 0.5), sides.left), sides.right - all)
                    // With as many choices on a side as there are keys it is at that edge, or at the one with more of them.
                    if let column = rows[0].firstIndex(where: { abs($0.midX - middle.x) < 2 }), counts.count == 1 {
                        let before = place, after = counts[0] - 1 - place
                        let toRight = after > 0 && after >= 9 - column, toLeft = before > 0 && before >= column
                        if toRight, !toLeft || after >= before { left = sides.right - all } else if toLeft { left = sides.left }
                    }
                    left += 10
                    var ends: [CGPoint?] = [nil]
                    for (up, count) in counts.reversed().enumerated() where count > 1 {
                        for column in [0, count - 1] where up > 0 || column != place {
                            ends.append(CGPoint(x: left + pitch * (Double(column) + 0.5), y: middle.y - row - Double(up) * 70))
                        }
                    }
                    for end in ends {
                        let before = field.stringValue
                        _ = try hold(middle, "\(index == 0 ? "system" : "ours")-menu-\(page)-\(UnicodeScalar(key)!.value)", for: 0.7, then: end)
                        // T and 5 share a place, so this says whether the letters are back.
                        if page == "123" { try tap(point("t", rows)) }
                        typed[index].append("\(key) held: " + field.stringValue.dropFirst(before.count))
                        if page == "123", field.stringValue.hasSuffix("t") { try tap(point("1", rows)) }
                    }
                }
            }
        }
        E2E.note("\(held) menus: \(typed[0])")
        for (its, mine) in zip(typed[0], typed[1]) { XCTAssertEqual(mine, its) }
    }

    /// From a choice to the next in the menu of a letter: 44, 49.4 and 59.2 pt where the keys are 46, 52.3 and 64.2 pt apart.
    private func choicesApart(_ rows: [[CGRect]]) -> Double { 44 + (rows[0][1].midX - rows[0][0].midX - 46) * 0.835 }

    /// Capitals have menus of their own. After shift and after delete they come later, so a slide that is early for
    /// them types the key. With caps lock they do not.
    func testHeldCapitalsOfferTheAccentsOfTheSystemKeyboard() throws {
        var typed: [[String]] = [[], []]
        for (index, keyboard) in ["en_US", "com.peterliu.wisper.keyboard"].enumerated() {
            let rows = try show(keyboard), row = rows[1][0].midY - rows[0][0].midY
            let shift = CGPoint(x: rows[2][0].midX, y: rows[2][0].midY), delete = CGPoint(x: rows[2].last!.midX, y: rows[2].last!.midY)
            func choose(_ key: String, _ steps: Double, up: Double = 1, after seconds: Double, _ name: String) throws {
                let before = field.stringValue, middle = point(key, rows)
                // The menu of i begins at the left edge, not above the key.
                let edge = rows[0][0].minX > 30 ? rows[0][0].minX - 5.5 : 0
                let x = key == "i" ? edge + 13 + (7.5 + steps) * choicesApart(rows) : middle.x + steps * choicesApart(rows)
                _ = try hold(middle, "\(index == 0 ? "system" : "ours")-\(name)", for: seconds, then: CGPoint(x: x, y: middle.y - row * up))
                typed[index].append("\(name): " + field.stringValue.dropFirst(before.count))
            }
            for (key, steps) in [("e", 1.0), ("s", 2), ("s", 5), ("i", -6), ("a", 1), ("n", -1)] {
                try tap(shift)
                try choose(key, steps, after: 1.8, "\(key) \(steps) after shift")
            }
            // Slid along the row to the next key: this is typed if the menu has not come.
            try tap(shift); try choose("e", 1, up: 0, after: 0.9, "early after shift")
            try tap(point("q", rows)); try tap(delete); try choose("e", 1, up: 0, after: 0.9, "early after delete")
            try tap(point("q", rows)); try choose("e", 1, up: 0, after: 0.9, "along the row after a letter")
            try tap(point("q", rows)); try tap(delete); try choose("e", 1, after: 1.8, "late after delete")
            try tap(point("q", rows)); try choose("e", 1, after: 0.8, "after a letter")
        }
        E2E.note("\(held) capitals: \(typed[0])")
        for (its, mine) in zip(typed[0], typed[1]) { XCTAssertEqual(mine, its) }
    }

    /// Holding delete: the same characters go at the same moments as on the system keyboard, first one by one, then
    /// two words at a time, whatever the words are made of.
    func testHoldingDeleteTakesWhatTheSystemKeyboardTakesAndWhen() throws {
        for (name, tidy, text) in [
            ("no smart delete", false, "Say hello, world! It's 4:30 - okay? (maybe) well-known at 3.5 or so... then one two three four five six seven"),
            ("English", true, "Say hello, world! It's 4:30 - okay? (maybe) well-known at 3.5 or so... then one two three four five six seven"),
            ("Chinese", true, "我今天有一个会议，要看一下这个功能。好的 mixed 中文 然后 👍👍 one two three four five six seven"),
        ] {
            let system = try holdDelete("en_US", on: text, tidy: tidy), ours = try holdDelete("com.peterliu.wisper.keyboard", on: text, tidy: tidy)
            E2E.note("holding delete, \(name): system \(system.map { String(format: "%.2f:%d", $0.at, $0.left) }.joined(separator: " "))")
            E2E.note("holding delete, \(name): ours \(ours.map { String(format: "%.2f:%d", $0.at, $0.left) }.joined(separator: " "))")
            XCTAssertGreaterThan(system.count, 24, "The system keyboard never came to whole words")
            XCTAssertLessThanOrEqual(abs(system.count - ours.count), 1, "\(name): not as many steps")
            for (index, (its, mine)) in zip(system, ours).enumerated() {
                // Before a sentence iOS tells other keyboards nothing, so the space there goes with the next step.
                let afterSentence = tidy && text.prefix(its.left).last.map { ".?!".contains($0) } == true
                XCTAssertTrue(mine.left == its.left || afterSentence && mine.left == its.left + 1, "\(name), step \(index + 1): \(mine.left) characters left instead of \(its.left)")
                // The system keyboard takes the first character a tenth of a second later than ours.
                XCTAssertEqual(mine.at, its.at, accuracy: 0.2, "\(name), step \(index + 1): seconds after the first")
            }
        }
    }

    /// Holds delete for five seconds: how many characters were left, and when, after the first one went.
    private func holdDelete(_ keyboard: String, on text: String, tidy: Bool) throws -> [(at: Double, left: Int)] {
        let rows = try show(keyboard, text: text, tidy: tidy)
        let before = field.label.split(separator: " ").count
        let delete = try XCTUnwrap(rows[2].last)
        try play([CGPoint(x: delete.midX, y: delete.midY)], held: 5)
        let changes = field.label.split(separator: " ").dropFirst(before).map { $0.split(separator: ":") }.map { (at: Double($0[0])!, left: Int($0[1])!) }
        let first = try XCTUnwrap(changes.first?.at, "Nothing was deleted")
        // Two words at once go character by character, not always in one go: only what is left after them counts.
        var steps: [(at: Double, left: Int)] = []
        for change in changes {
            if let last = steps.last, change.at - first - last.at < (steps.count > 21 ? 0.2 : 0.05) { steps[steps.count - 1].left = change.left } else { steps.append((change.at - first, change.left)) }
        }
        return steps
    }

    /// A key of any page by what it types. "1" changes between 123 and the letters, "2" between 123 and #+=.
    private func point(_ key: String, _ rows: [[CGRect]]) -> CGPoint {
        let box: CGRect
        switch key {
        case "1": box = rows[3].first!
        case "2": box = rows[2].first!
        case "delete": box = rows[2].last!
        case "return": box = rows[3].last!
        case " ": box = rows[3].max { $0.width < $1.width }!
        case "5": box = rows[0][4]
        case "-", "/", ":", ";", "(", ")", "$", "&", "@", "\"":
            let place = Array("-/:;()$&@\"").firstIndex(of: Character(key))!
            return CGPoint(x: rows[0][place].midX, y: rows[1][0].midY)
        case ".", ",", "?", "!", "'":
            // Five keys where the letters have seven.
            let place = Double(Array(".,?!'").firstIndex(of: Character(key))!)
            let first = rows[2][1].minX, width = (rows[2][7].maxX - first) / 5
            return CGPoint(x: first + width * (place + 0.5), y: rows[2][1].midY)
        default: box = letter(Character(key), rows)
        }
        return CGPoint(x: box.midX, y: box.midY)
    }

    private func letter(_ letter: Character, _ rows: [[CGRect]]) -> CGRect {
        for (index, letters) in ["qwertyuiop", "asdfghjkl", "⇧zxcvbnm"].enumerated() {
            if let at = Array(letters).firstIndex(of: letter) { return rows[index][at] }
        }
        XCTFail("No key \(letter)")
        return .zero
    }

    /// A space, the letters in the middle of their keys, then one tap at `point`: what was typed after the space, in small letters.
    private func type(_ word: String, then point: CGPoint, _ rows: [[CGRect]]) throws -> String {
        let space = CGPoint(x: rows[3][1].midX, y: rows[3][1].midY)
        try play([space] + word.map { let key = letter($0, rows); return CGPoint(x: key.midX, y: key.midY) } + [point])
        // The last run of letters: the space may have corrected the word before it, to a longer or a shorter one,
        // and in a field for addresses a full stop is where the space bar was.
        return (field.stringValue.components(separatedBy: CharacterSet.letters.inverted).last ?? "").lowercased()
    }

    // MARK: Reading the screen

    private func compare(_ mine: CGRect, _ its: CGRect, _ name: String) {
        E2E.note("\(held) \(name): ours \(mine) system \(its)")
        for (side, a, b) in [("left", mine.minX, its.minX), ("right", mine.maxX, its.maxX), ("top", mine.minY, its.minY), ("bottom", mine.maxY, its.maxY)] {
            // Two pixels of the screen, and a little for how their edges are read. On the closed iPhone Duo iOS gives
            // a keyboard nothing of the outer 7 points, and the system's outer keys reach two pixels into them.
            let isCutOff = side == "left" && b < 8.5 || side == "right" && b > display.size.width - 8.5
            XCTAssertEqual(a, b, accuracy: isCutOff ? 1.1 : 0.8, "\(held) \(name): \(side) edge")
        }
    }

    private var held = ""

    private func layers(of keyboard: String) throws -> [String: [[CGRect]]] {
        var layers: [String: [[CGRect]]] = [:]
        layers["letters"] = try show(keyboard)
        for name in ["123", "#+="] {
            let rows = try XCTUnwrap(layers[name == "123" ? "letters" : "123"])
            let key = try XCTUnwrap(name == "123" ? rows[3].first : rows[2].first)
            try tap(CGPoint(x: key.midX, y: key.midY))
            Thread.sleep(forTimeInterval: 0.5)
            layers[name] = try read("\(keyboard.hasPrefix("com") ? "ours" : "system")-\(name == "123" ? "numbers" : "symbols")")
        }
        return layers
    }

    /// Opens the field with this keyboard and returns its rows of keys.
    private func show(_ keyboard: String, assisted: Bool = false, type: Int = 0, text: String = "", tidy: Bool = true, smart: Bool = false, dark: Bool = false, asParagraphs: Bool = false, guessing: Bool = true, asked: Bool = true) throws -> [[CGRect]] {
        host.terminate()
        // Not asked for, the keyboard is the one used last, if the system lets it into this kind of field.
        host.launchEnvironment = ["FIELD_KEYBOARD": asked ? keyboard : "the last one", "FIELD_ASSISTED": assisted ? "1" : "0", "FIELD_TYPE": "\(type)", "FIELD_TEXT": text, "FIELD_TIDY": tidy ? "1" : "0", "FIELD_SMART": smart ? "1" : "0", "FIELD_DARK": dark ? "1" : "0", "FIELD_INLINE": guessing ? "1" : "0"]
        // In the size apps usually have, and with room for several lines.
        if asParagraphs { host.launchEnvironment.merge(["FIELD_FONT": "17", "FIELD_HEIGHT": "110"]) { $1 } }
        // Both are keyboards for English, and a field that asks for one of them gets the one that was used last.
        if asked { E2E.useForEnglish(keyboard.hasPrefix("com") ? keyboard : "en_US@sw=QWERTY;hw=Automatic") }
        host.launch()
        XCTAssertTrue(field.waitForExistence(timeout: 10), "The test field did not open")
        Thread.sleep(forTimeInterval: 2)
        if keyboard.hasPrefix("com") {
            let keys = E2E.keyboard.buttons["expand-button"].firstMatch
            XCTAssertTrue(keys.waitForExistence(timeout: 8), "BetterWisper's keyboard did not come up")
            if keys.stringValue != "expanded" { keys.tap(); Thread.sleep(forTimeInterval: 1) }
        }
        let rows = try read("\(keyboard.hasPrefix("com") ? "ours" : "system")-letters")
        // Comparing a keyboard with itself would prove nothing. Ours has its blue button above the keys, the system's has none.
        if asked, let pixels = Pixels(XCUIScreen.screens[display.index].screenshot().image, upsideDown: isUpsideDown), let top = rows[0].map(\.minY).min() {
            var blue = 0
            for y in stride(from: top - 70, to: top - 4, by: 2) {
                for x in stride(from: 0, to: display.size.width, by: 2) {
                    let colour = pixels.colour(CGPoint(x: x, y: y))
                    if colour[2] > 200, colour[0] < 70 { blue += 1 }
                }
            }
            XCTAssertEqual(blue >= 30, keyboard.hasPrefix("com"), "Asked for \(keyboard), and the other keyboard came up (\(blue) blue points above the keys)")
        }
        try findTheTurn(rows)
        return rows
    }

    /// Mistyped words come out as on the system keyboard, and what it leaves alone stays. Delete right after a correction
    /// brings back what was typed.
    func testMistakesAreCorrectedAsOnTheSystemKeyboard() throws {
        let phrases = [
            "i thibk there is still sowmthing iff", "i juat type as usual and on proginal keyboad iw ont have issue like these", "leta tey to match the original",
            "i think there is still soemthjng thats missing", "see you tonorrow", "some peopel", "my keyboad", "a probllem", "it isbgood", "i amnhere", "inthe", "thed og", "i dont", "youre right",
            "well see", "were late", "id like", "see you monday", "my iphone", "i am on ny way", "let ne know",
            "lol", "gonna", "ok", "use fastapi", "come form work", "the form",
            // What is right stays: names, abbreviations, words said long, and "lets" where it is a verb.
            "hi tim", "luke is here", "ask the cto", "see you thu", "ask heyyy", "it lets me", "so lets go", "the nwe phone", "to od list",
            // A slip in a word leaves the word before it alone, a space one key late is moved back, and were, well and its are words.
            "the nbaby", "open xcode", "trains hould", "die dhalfway", "will vbe", "were there any", "well let me think", "in its early stages",
        ]
        var lines: [[String]] = [], undone: [[String]] = []
        for keyboard in ["en_US", "com.peterliu.wisper.keyboard"] {
            let rows = try show(keyboard, assisted: true, guessing: false)
            func keys(_ text: String) -> [CGPoint] { text.map { point(String($0), rows) } }
            let back = CGPoint(x: rows[3].last!.midX, y: rows[3].last!.midY), delete = CGPoint(x: rows[2].last!.midX, y: rows[2].last!.midY)
            func line() -> String { (field.stringValue.components(separatedBy: "\n").last ?? "").replacingOccurrences(of: "\u{2019}", with: "'") }
            var mine: [String] = []
            // What finding the way of the touches typed is not part of the first sentence.
            try play([back])
            for phrase in phrases {
                try play(keys(phrase + " "))
                Thread.sleep(forTimeInterval: 0.6)
                mine.append(line())
                try play([back])
                Thread.sleep(forTimeInterval: 0.3)
            }
            lines.append(mine)
            try play(keys("i liek "))
            Thread.sleep(forTimeInterval: 0.6)
            var steps = [line()]
            // Deleted and typed again, twice: does the keyboard give in?
            let again = Array(repeating: delete, count: 5) + keys("liek ")
            for next in [[delete], keys(" "), keys("it "), Array(repeating: delete, count: 8) + keys("liek "), again, again, keys("and liek ")] {
                try play(next)
                Thread.sleep(forTimeInterval: 0.6)
                steps.append(line())
            }
            undone.append(steps)
            E2E.note("\(held) corrections, \(keyboard): \(mine) then \(steps)")
        }
        // The system keyboard writes "thu" in one run and "Thu" in the next, after what it has learned.
        for (phrase, (its, mine)) in zip(phrases, zip(lines[0], lines[1])) { XCTAssertEqual(phrase == "see you thu" ? mine.lowercased() : mine, phrase == "see you thu" ? its.lowercased() : its, phrase) }
        // Both keyboards remember what they were taught in earlier runs, so only a first run shows the lesson itself.
        // On the system keyboard's first run it was this:
        let lesson = ["I like ", "I like", "I like ", "I like it ", "I liek ", "I liek ", "I liek ", "I liek and liek "]
        let learned = ["I liek ", "I liek", "I liek ", "I liek it ", "I liek ", "I liek ", "I liek ", "I liek and liek "]
        XCTAssertTrue(undone[1] == lesson || undone[1] == learned, "Taking a correction back: \(undone[1])")
        // Else this proves nothing.
        XCTAssertTrue(lines[0].contains("The dog "))
        XCTAssertTrue(lines[0].contains("See you tomorrow "))
    }

    /// Deleting does not teach the keyboard anything by itself. Only a correction that the user takes back, by deleting
    /// into the corrected word and typing it once more as before, is not made again.
    func testOnlyACorrectionTakenBackIsLearnedAsOnTheSystemKeyboard() throws {
        var all: [[[String]]] = []
        for keyboard in ["en_US", "com.peterliu.wisper.keyboard"] {
            let rows = try show(keyboard, assisted: true, guessing: false)
            func keys(_ text: String) -> [CGPoint] { text.map { point(String($0), rows) } }
            let back = CGPoint(x: rows[3].last!.midX, y: rows[3].last!.midY), delete = CGPoint(x: rows[2].last!.midX, y: rows[2].last!.midY)
            func line() -> String { (field.stringValue.components(separatedBy: "\n").last ?? "").replacingOccurrences(of: "\u{2019}", with: "'") }
            func deletes(_ count: Int) -> [CGPoint] { Array(repeating: delete, count: count) }
            let cases: [[[CGPoint]]] = [
                // A delete somewhere else, after other words.
                [keys("thibk "), keys("ok "), [delete], keys(" "), keys("thibk "), keys("thibk ")],
                // Only the space after the corrected word.
                [keys("a freind "), [delete], keys(" "), keys("freind ")],
                // Into the corrected word, and its end typed as before.
                [keys("a recieve "), deletes(5) + keys("ieve "), keys("recieve ")],
                // Into the corrected word, and then another word.
                [keys("a wrold "), deletes(6) + keys("cat "), keys("wrold "), keys("wrold ")],
            ]
            var mine: [[String]] = []
            try play([back])
            for steps in cases {
                var seen: [String] = []
                for step in steps {
                    try play(step)
                    Thread.sleep(forTimeInterval: 0.6)
                    seen.append(line())
                }
                mine.append(seen)
                try play([back])
                Thread.sleep(forTimeInterval: 0.3)
            }
            all.append(mine)
            E2E.note("\(held) corrections taken back, \(keyboard): \(mine)")
        }
        // Both keyboards remember what they were taught in earlier runs, so only a first run shows the lesson itself.
        // On the system keyboard's first run it was this:
        let lesson = [
            ["Think ", "Think ok ", "Think ok", "Think ok ", "Think ok think ", "Think ok think think "],
            ["A friend ", "A friend", "A friend ", "A friend friend "],
            ["A receive ", "A recieve ", "A recieve recieve "],
            ["A world ", "A cat ", "A cat wrold ", "A cat wrold wrold "],
        ]
        var learned = lesson
        (learned[2][0], learned[3][0]) = ("A recieve ", "A wrold ")
        // Nothing is learned from the first two, whatever run this is.
        for (name, its) in zip(["The system keyboard", "Ours"], all) {
            XCTAssertTrue(its == lesson || its == learned, "\(name): \(its)")
        }
    }

    /// Whoever starts typing as soon as a field has the cursor loses no more letters than on the system keyboard.
    func testTheFirstKeyCountsAsSoonAsOnTheSystemKeyboard() throws {
        var waits: [[Double]] = []
        for keyboard in ["en_US", "com.peterliu.wisper.keyboard"] {
            let g = point("g", try show(keyboard))
            host.terminate()
            host.launchEnvironment["FIELD_REFOCUS"] = "1"
            host.launch()
            XCTAssertTrue(field.waitForExistence(timeout: 10), "The test field did not open")
            // Short taps all the time, while the keyboard comes and goes.
            let taps = (0..<450).map { FastTouch(point: turn(g, display.size), down: Double($0) * 0.05, up: Double($0) * 0.05 + 0.025) }
            try FastTouches.play(taps, onDisplay: try displayNumber())
            waits.append(field.label.split(separator: " ").compactMap { entry in
                let times = entry.split(separator: ">").compactMap { Double($0) }
                return times.count == 2 ? times[1] - times[0] : nil
            }.dropFirst().sorted())
            E2E.note("\(held) the first key after, \(keyboard): \(waits.last!.map { Int($0 * 1000) }) ms")
            XCTAssertGreaterThanOrEqual(waits.last!.count, 4, "\(keyboard): too few beginnings to judge by")
        }
        let middle = waits.map { $0.isEmpty ? 9 : $0[$0.count / 2] }
        XCTAssertLessThan(middle[1], middle[0] + 0.06, "Seconds until the first key counts")
    }

    /// Starts a keyboard from nothing under a stream of taps, and says what the field got and how long after it took the
    /// cursor its first letter came. The process ids show that the keyboard really was not running before.
    private func startFromNothing(_ keyboard: String, process: String, taps: [CGPoint], every gap: Double, assisted: Bool = false) throws -> (text: String, wait: Double?) {
        host.terminate()
        let ended = E2E.keyboardProcesses(process, ending: true)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(E2E.keyboardProcesses(process), [], "\(process) was to be ended and is still running")
        // The field waits with taking the cursor until the taps are well under way.
        host.launchEnvironment = ["FIELD_KEYBOARD": keyboard, "FIELD_FIRST": "3", "FIELD_ASSISTED": assisted ? "1" : "0"]
        E2E.useForEnglish(keyboard)
        host.launch()
        XCTAssertTrue(field.waitForExistence(timeout: 10), "The test field did not open")
        XCTAssertEqual(E2E.keyboardProcesses(process), [], "\(process) started before the field had the cursor")
        let count = Int(9 / gap)
        try FastTouches.play((0..<count).map { FastTouch(point: turn(taps[$0 % taps.count], display.size), down: Double($0) * gap, up: Double($0) * gap + gap / 2) }, onDisplay: try displayNumber())
        let now = E2E.keyboardProcesses(process)
        XCTAssertEqual(now.count, 1, "\(process) should be the keyboard that typed")
        XCTAssertTrue(Set(now).isDisjoint(with: ended), "\(process) is the process from before")
        let times = field.label.split(separator: " ").first?.split(separator: ">").compactMap { Double($0) } ?? []
        return (field.stringValue, times.count == 2 ? times[1] - times[0] : nil)
    }

    private static let ours = "com.peterliu.wisper.keyboard", bare = "com.peterliu.wisper.e2e.field.bare"

    /// When iOS has ended the keyboard's process, the next field has to start it again. BetterWisper's keyboard then types
    /// its first letter not much later than a keyboard with a single key and nothing else would.
    func testStartedFromNothingTheFirstKeyIsNotFarBehindABareKeyboard() throws {
        let g = point("g", try show(Self.ours))
        E2E.list(keyboard: Self.bare, true)
        defer { E2E.list(keyboard: Self.bare, false) }
        // The simulator takes a moment to know of it.
        Thread.sleep(forTimeInterval: 2)
        var middle: [Double] = []
        for (keyboard, process) in [(Self.bare, "BetterWisperE2EBare"), (Self.ours, "BetterWisperKeyboard")] {
            var waits: [Double] = []
            for _ in 0..<6 {
                let start = try startFromNothing(keyboard, process: process, taps: [g], every: 0.05)
                if let wait = start.wait, start.text.hasPrefix("ggg") { waits.append(wait) }
            }
            E2E.note("\(held) the first letter after the cursor, \(process) started from nothing: \(waits.map { Int($0 * 1000) }) ms")
            // The first start after an installation is slower than any after it.
            waits = waits.dropFirst().sorted()
            XCTAssertGreaterThanOrEqual(waits.count, 4, "\(process): too few starts to judge by")
            middle.append(waits.isEmpty ? 9 : waits[waits.count / 2])
        }
        // Under a test both take about a second and a half longer than in a person's hands, and BetterWisper's about
        // 0.18 s longer than the bare one, of which its many keys being read out to the test is a part.
        XCTAssertLessThan(middle[1], middle[0] + 0.3, "Seconds from the cursor to the first letter, started from nothing")
    }

    /// While the keyboard gets its other layers and the dictionary ready, a moment after it appears, no key waits for it.
    func testStartedFromNothingNoKeyWaitsForTheDictionary() throws {
        let g = point("g", try show(Self.ours))
        var longest: [Double] = []
        for _ in 0..<4 {
            Thread.sleep(forTimeInterval: 1.5)
            let before = E2E.typingProbe().count
            XCTAssertTrue(try startFromNothing(Self.ours, process: "BetterWisperKeyboard", taps: [g], every: 0.05).text.hasPrefix("ggg"))
            Thread.sleep(forTimeInterval: 1.5)
            // "time down g waited took": how long after the finger came down the keyboard got to it.
            var waits: [Double] = [], steps: [Double] = []
            for line in E2E.typingProbe().dropFirst(before) {
                let parts = line.split(separator: " ")
                guard parts.count == 5, let waited = Double(parts[3]), let took = Double(parts[4]) else { continue }
                if parts[1] == "down" { waits.append(waited) }
                if parts[1] == "prepare" { steps.append(took) }
            }
            XCTAssertGreaterThan(waits.count, 30, "The keyboard wrote down too few keys to judge by")
            E2E.note("\(held) started from nothing, the longest a key waited: \(Int(waits.max() ?? 0)) ms of \(waits.count) keys; the steps took \(steps.map { Int($0) }) ms")
            // It gets ready in steps, and none of them is long.
            XCTAssertGreaterThanOrEqual(steps.count, 8, "The steps in which the keyboard gets ready")
            XCTAssertLessThan(steps.max() ?? 999, 60, "Milliseconds one step took")
            longest.append(waits.max() ?? 999)
        }
        // Done all at once, the longest wait of a start was 113 to 123 ms under this test; in steps it is 31 to 92, most
        // of that being what a test adds by reading the keys out where the keyboard has just appeared. In a person's
        // hands it was 65 to 80 ms and is 15 to 20, which is what a key waits at any time.
        longest.sort()
        XCTAssertLessThan((longest[1] + longest[2]) / 2, 95, "Milliseconds the slowest key of a start waited, in the middle of four starts: \(longest)")
    }

    /// The keyboard takes touches on all of its keys as soon as it takes any: a space right after the first letter is
    /// not lost. (While it came up it used to slide to its full height, and until that was over iOS sent it no touches
    /// on its lower keys.)
    func testStartedFromNothingTheLowerKeysCountAsSoonAsTheUpperOnes() throws {
        let rows = try show(Self.ours)
        for (name, keys) in [("g and space", [point("g", rows), point(" ", rows)]), ("g and m", [point("g", rows), point("m", rows)])] {
            for _ in 0..<3 {
                let text = try startFromNothing(Self.ours, process: "BetterWisperKeyboard", taps: keys, every: 0.05).text
                E2E.note("\(held) started from nothing and typing \(name) in turn: \(text.prefix(12).replacingOccurrences(of: " ", with: "_")) (\(text.count))")
                XCTAssertGreaterThan(text.count, 30, "Too few letters to judge by")
                let first = Array(text.prefix(12))
                for (one, next) in zip(first, first.dropFirst()) {
                    XCTAssertNotEqual(one, next, "\(name) were tapped in turn, and one of them is missing: \(String(first).replacingOccurrences(of: " ", with: "_"))")
                }
            }
        }
    }

    /// A word that is typed at once, before the dictionary is ready, is corrected like any later one.
    func testStartedFromNothingTheFirstWordIsCorrected() throws {
        let rows = try show(Self.ours, assisted: true)
        let word = [point("t", rows), point("e", rows), point("h", rows), point(" ", rows)]
        for _ in 0..<3 {
            Thread.sleep(forTimeInterval: 1.5)
            let before = E2E.typingProbe().count
            let text = try startFromNothing(Self.ours, process: "BetterWisperKeyboard", taps: word, every: 0.04, assisted: true).text.lowercased()
            E2E.note("\(held) started from nothing and typing teh: \(text.prefix(40))")
            // The first taps may meet a keyboard that is not all there, and leave "hteh" or the like. A whole word never stays.
            XCTAssertGreaterThan(text.components(separatedBy: "the ").count, 10, "The word was typed and corrected many times over")
            var words = text.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
            // The keyboard may come in at the last letter: "h teh the the". After a stray letter the word stays as it
            // is, by the rule and as on the system keyboard ("w ont"), so that one word is not judged.
            if let first = words.first, first.count == 1, !["a", "i"].contains(first) { words.removeFirst(2) }
            XCTAssertFalse(words.contains("teh"), "A word went uncorrected: \(text.prefix(40))")
            // And the keyboard's own account: before every space it typed, it asked the dictionary about the word.
            Thread.sleep(forTimeInterval: 1.5)
            // (Where the keyboard comes in at the space itself there is no word before it to ask about.)
            var asked = false, spaces = 0, letters = 0
            for line in E2E.typingProbe().dropFirst(before) {
                let parts = line.split(separator: " ")
                guard parts.count == 5 else { continue }
                if parts[1] == "correct" { asked = true }
                if parts[1] == "type", parts[2] != "space" { letters += 1 }
                if parts[1] == "type", parts[2] == "space" {
                    if letters > 0 { XCTAssertTrue(asked, "Space number \(spaces + 1) was typed without asking the dictionary") }
                    (asked, spaces, letters) = (false, spaces + 1, 0)
                }
            }
            XCTAssertGreaterThan(spaces, 10, "The keyboard wrote down too few words to judge by")
        }
    }

    /// A finger that moves a little while it taps means the key it landed on, and only further away the key it lifts from.
    func testASlipTypesTheSameKeyAsOnTheSystemKeyboard() throws {
        var typed: [[String: String]] = [[:], [:]]
        for (index, keyboard) in ["en_US", "com.peterliu.wisper.keyboard"].enumerated() {
            let rows = try show(keyboard, text: "x")
            let g = point("g", rows), h = point("h", rows), t = point("t", rows), c = point("c", rows), space = point(" ", rows)
            let border = (g.x + h.x) / 2, under = (rows[0][0].maxY + rows[1][0].minY) / 2, below = (rows[2][1].maxY + rows[3][0].minY) / 2
            // Where it lands, and which way it goes from there.
            let slips: [(String, CGPoint, CGVector)] = [
                ("g to h", CGPoint(x: border - 5, y: g.y), CGVector(dx: 1, dy: 0)), ("h to g", CGPoint(x: border + 5, y: g.y), CGVector(dx: -1, dy: 0)),
                ("t to g", CGPoint(x: (t.x + g.x) / 2, y: under - 4), CGVector(dx: 0, dy: 1)), ("g to h, downwards", CGPoint(x: border - 5, y: g.y - 10), CGVector(dx: 1, dy: 1)),
                ("c to space", CGPoint(x: c.x, y: below - 13), CGVector(dx: 0, dy: 1)), ("space to c", CGPoint(x: c.x, y: below + 3), CGVector(dx: 0, dy: -1)),
            ]
            XCTAssertGreaterThan(space.x, 0)
            for (name, from, way) in slips {
                for far in [12, 16, 20, 24] as [CGFloat] {
                    // A letter in between: two spaces in a row would make a full stop.
                    try tap(point("q", rows))
                    Thread.sleep(forTimeInterval: 0.2)
                    let before = field.stringValue, touch = FastTouch(point: turn(from, display.size), down: 0, up: 0.1)
                    touch.end = turn(CGPoint(x: from.x + way.dx * far, y: from.y + way.dy * far), display.size)
                    touch.slides = 0.02
                    touch.takes = 0.06
                    try FastTouches.play([touch], onDisplay: try displayNumber())
                    Thread.sleep(forTimeInterval: 0.35)
                    let after = field.stringValue
                    typed[index]["\(name) \(Int(far))"] = after.hasPrefix(before) ? String(after.dropFirst(before.count)) : "now ends in \(after.suffix(3))"
                }
            }
        }
        for (name, its) in typed[0].sorted(by: { $0.key < $1.key }) { XCTAssertEqual(typed[1][name], its, "\(held) \(name) points") }
        E2E.note("\(held) slips, system: \(typed[0].sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" })")
        // Else this proves nothing.
        XCTAssertEqual(typed[0]["g to h 12"], "g")
        XCTAssertEqual(typed[0]["g to h 24"], "h")
    }

    private func displayNumber() throws -> Int64 {
        display.index == 0 ? 0 : Int64(try XCTUnwrap(XCUIScreen.screens[display.index].value(forKey: "displayID") as? Int))
    }

    /// The space bar, held, moves the cursor: as far as the finger goes, further when it is fast, and by lines.
    /// Where the cursor is shows in where the next letter goes.
    func testHoldingSpaceMovesTheCursorAsOnTheSystemKeyboard() throws {
        let line = "the quick brown fox jumps over it and on", lines = "one two three four\nfive six\nseven eight nine ten"
        // The name, the text, how long the space bar is held, where the finger goes then, and how long that takes.
        let cases: [(String, String, Double, CGVector?, Double)] = [
            ("a short touch", line, 0.3, nil, 0), ("held", line, 1, nil, 0),
            ("slowly", line, 0.8, CGVector(dx: -80, dy: 0), 2), ("at once", line, 0.45, CGVector(dx: -60, dy: 0), 0.6),
            ("fast", line, 0.8, CGVector(dx: -100, dy: 0), 0.4), ("faster", line, 0.8, CGVector(dx: -110, dy: 0), 0.2),
            ("beyond the start", line, 0.8, CGVector(dx: -220, dy: 0), 0.4), ("emoji", "one \u{1F600} two \u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467} three", 0.8, CGVector(dx: -100, dy: 0), 1.5),
            ("a line up", lines, 0.8, CGVector(dx: 0, dy: -20), 0.8), ("two lines up", lines, 0.8, CGVector(dx: 0, dy: -41), 0.8),
            ("a broken line up", "the quick brown fox jumps over it and on to the next one as if it was not tired of it at all, then it stops and looks around for another", 0.8, CGVector(dx: 0, dy: -20), 0.8),
            ("beyond the start of a line", lines, 0.8, CGVector(dx: -170, dy: 0), 0.4),
        ]
        var places: [[String: Int]] = [[:], [:]]
        for (index, keyboard) in ["en_US", "com.peterliu.wisper.keyboard"].enumerated() {
            for (name, text, seconds, way, takes) in cases {
                let rows = try show(keyboard, text: text, asParagraphs: true)
                let space = point(" ", rows), before = field.stringValue
                let pixels = try hold(space, "\(index == 0 ? "system" : "ours")-space \(name)", for: seconds, then: way.map { CGPoint(x: space.x + $0.dx, y: space.y + $0.dy) }, taking: takes)
                if name == "held" || name == "slowly" {
                    for key in [rows[1][4], rows[0][0], rows[2][0], rows[2].last!, rows[3].last!] {
                        let colour = pixels.colour(CGPoint(x: key.minX + 6, y: key.midY)), (drawn, _) = pixels.drawing(on: key)
                        XCTAssertNil(drawn, "\(held) \(name): the keys are not blank")
                        for (a, b) in zip(colour, [242, 242, 247]) { XCTAssertEqual(Double(a), Double(b), accuracy: 3, "\(held) \(name): the colour of blank keys is \(colour)") }
                    }
                }
                XCTAssertEqual(field.stringValue, name == "a short touch" ? before + " " : before, "\(held) \(name)")
                let held = field.stringValue
                try tap(point("x", rows))
                let after = field.stringValue
                XCTAssertEqual(after.count, held.count + 1, "\(held) \(name): the next letter")
                places[index][name] = held.count - held.commonPrefix(with: after).count
            }
        }
        E2E.note("\(held) space: " + cases.map { "\($0.0): \(places[0][$0.0]!) \(places[1][$0.0]!)" }.joined(separator: ", "))
        // No app tells where it breaks a line, so there ours comes only near.
        // The same fast slide takes the system's own cursor two or three characters further one time than another.
        for (name, its) in places[0] { XCTAssertEqual(Double(places[1][name]!), Double(its), accuracy: name.hasPrefix("fast") ? 3 : (name == "a broken line up" ? 12 : 1), "\(held) \(name): characters from the end") }
    }

    /// The keys on the screen, row by row: the white boxes of the four lowest rows.
    private func read(_ name: String) throws -> [[CGRect]] {
        var best: [[CGRect]] = []
        for (index, screen) in XCUIScreen.screens.enumerated() {
            let shot = screen.screenshot()
            for upsideDown in [false, true] {
                guard let pixels = Pixels(shot.image, upsideDown: upsideDown) else { continue }
                let rows = pixels.keyRows()
                guard rows.count == 4, rows.allSatisfy({ $0.count >= 3 }) else { continue }
                best = rows
                display = (index, pixels.size)
                isUpsideDown = upsideDown
                held = "\(index == 0 ? "closed" : "open") \(pixels.size.width > pixels.size.height ? "sideways" : "upright"),"
                try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(E2E.directory)/geometry-\(held.dropLast().replacingOccurrences(of: " ", with: "-"))-\(name).png"))
            }
        }
        if best.isEmpty {
            for (index, screen) in XCUIScreen.screens.enumerated() {
                try? screen.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(E2E.directory)/geometry-unreadable-\(index)-\(name).png"))
            }
        }
        return try XCTUnwrap(best.isEmpty ? nil : best, "No keyboard can be read from the screen (\(name))")
    }

    // MARK: Touching it

    /// The screen the keyboard is on, the main one or the other, and its size as it is held.
    private var display: (index: Int, size: CGSize) = (0, .zero)

    private var isUpsideDown = false

    /// Touches are given as if the phone were upright, and which way that is depends on how it was turned and on
    /// which of the iPhone Duo's screens is lit. Whichever way types a G is the right one.
    private var turn: (CGPoint, CGSize) -> CGPoint = { point, _ in point }

    private func findTheTurn(_ rows: [[CGRect]]) throws {
        let ways: [(CGPoint, CGSize) -> CGPoint] = display.size.width > display.size.height
            ? [{ CGPoint(x: $1.height - $0.y, y: $0.x) }, { CGPoint(x: $0.y, y: $1.width - $0.x) }]
            : [{ point, _ in point }, { CGPoint(x: $1.width - $0.x, y: $1.height - $0.y) }]
        let before = field.stringValue
        for way in ways {
            turn = way
            try tap(CGPoint(x: rows[1][4].midX, y: rows[1][4].midY))
            if field.stringValue.lowercased() == before.lowercased() + "g" { return }
        }
        XCTFail("No touch reaches the keyboard")
    }

    private func tap(_ point: CGPoint) throws { try play([point]) }

    /// The screen while a key is held, or at the end of the slide that follows.
    private func hold(_ point: CGPoint, _ name: String, for seconds: Double = 0.45, then end: CGPoint? = nil, taking slide: Double = 0.4) throws -> Pixels {
        let number = display.index == 0 ? 0 : try XCTUnwrap(XCUIScreen.screens[display.index].value(forKey: "displayID") as? Int)
        let touch = FastTouch(point: turn(point, display.size), down: 0, up: seconds + (end == nil ? 0 : slide + 0.4)), done = DispatchSemaphore(value: 0)
        if let end {
            touch.end = turn(end, display.size)
            touch.slides = seconds
            touch.takes = slide
        }
        DispatchQueue.global().async {
            try? FastTouches.play([touch], onDisplay: Int64(number))
            done.signal()
        }
        Thread.sleep(forTimeInterval: end != nil ? seconds + slide + 0.1 : (seconds > 0.5 ? seconds - 0.1 : 0.2))
        let shot = XCUIScreen.screens[display.index].screenshot()
        done.wait()
        try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(E2E.directory)/pressed-\(name).png"))
        Thread.sleep(forTimeInterval: 0.4)
        return try XCTUnwrap(Pixels(shot.image, upsideDown: isUpsideDown))
    }

    /// One finger after the other, about six a second.
    private func play(_ points: [CGPoint], held: Double = 0.1) throws {
        let number = display.index == 0 ? 0 : try XCTUnwrap(XCUIScreen.screens[display.index].value(forKey: "displayID") as? Int)
        let touches = points.enumerated().map { index, point in
            FastTouch(point: turn(point, display.size), down: Double(index) * 0.16, up: Double(index) * 0.16 + held)
        }
        try FastTouches.play(touches, onDisplay: Int64(number))
        Thread.sleep(forTimeInterval: 0.5)
    }
}

/// A picture of the screen, pixel by pixel.
private struct Pixels {
    let size: CGSize
    private let bytes: [UInt8]
    private let width, height: Int
    private let scale: Double

    init?(_ image: UIImage, upsideDown: Bool) {
        // Drawn again, so that a picture taken with the phone turned is the right way up.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let size = image.size.width > 1000 ? CGSize(width: image.size.width / 3, height: image.size.height / 3) : image.size
        let drawn = UIGraphicsImageRenderer(size: size, format: format).image { context in
            if upsideDown {
                context.cgContext.translateBy(x: size.width, y: size.height)
                context.cgContext.rotate(by: .pi)
            }
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let picture = drawn.cgImage else { return nil }
        (width, height) = (picture.width, picture.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        self.bytes = bytes
        self.size = size
        scale = Double(width) / size.width
    }

    func colour(_ point: CGPoint) -> [Int] {
        let at = (min(height - 1, max(0, Int(point.y * scale))) * width + min(width - 1, max(0, Int(point.x * scale)))) * 4
        return (0..<3).map { Int(bytes[at + $0]) }
    }

    private func isLike(_ colour: [Int], _ x: Int, _ y: Int, _ tolerance: Int) -> Bool {
        (0..<3).allSatisfy { abs(Int(bytes[(y * width + x) * 4 + $0]) - colour[$0]) <= tolerance }
    }

    /// How far this colour reaches from here to each side.
    func patch(around point: CGPoint, within tolerance: Int) -> CGRect {
        let colour = self.colour(point), x = Int(point.x * scale), y = Int(point.y * scale)
        var (left, right, top, bottom) = (x, x, y, y)
        while left > 0, isLike(colour, left - 1, y, tolerance) { left -= 1 }
        while right < width - 1, isLike(colour, right + 1, y, tolerance) { right += 1 }
        while bottom < height - 1, isLike(colour, x, bottom + 1, tolerance) { bottom += 1 }
        // Between its side and the letter nothing is in the way upwards.
        let column = left + (right - left) / 5
        while top > 0, isLike(colour, column, top - 1, tolerance) { top -= 1 }
        return CGRect(x: Double(left) / scale, y: Double(top) / scale, width: Double(right + 1 - left) / scale, height: Double(bottom + 1 - top) / scale)
    }

    /// The box around what is drawn on a plain patch.
    func mark(in box: CGRect) -> CGRect? {
        let plain = colour(CGPoint(x: box.midX, y: box.maxY - 4))
        guard box.width > 20, box.height > 20 else { return nil }
        var (left, right, top, bottom) = (width, 0, height, 0)
        for y in Int((box.minY + 6) * scale)..<Int((box.maxY - 3) * scale) {
            for x in Int((box.minX + 8) * scale)..<Int((box.maxX - 8) * scale) where !isLike(plain, x, y, 70) {
                (left, right, top, bottom) = (min(left, x), max(right, x), min(top, y), max(bottom, y))
            }
        }
        guard right >= left, bottom >= top else { return nil }
        return CGRect(x: Double(left) / scale, y: Double(top) / scale, width: Double(right + 1 - left) / scale, height: Double(bottom + 1 - top) / scale)
    }

    /// The box around what is drawn on a key, and how much of it there is, in points of full colour.
    func drawing(on key: CGRect) -> (CGRect?, Double) {
        guard key.width > 10, key.height > 10 else { return (nil, 0) }
        let plain = colour(CGPoint(x: key.minX + 4, y: key.midY))[1]
        var (left, right, top, bottom, ink, most) = (width, 0, height, 0, 0.0, 0)
        for y in Int((key.minY + 3) * scale)..<Int((key.maxY - 3) * scale) {
            for x in Int((key.minX + 3) * scale)..<Int((key.maxX - 3) * scale) {
                let away = abs(Int(bytes[(y * width + x) * 4 + 1]) - plain)
                if away > 12 { ink += Double(away) }
                most = max(most, away)
                if away > 70 { (left, right, top, bottom) = (min(left, x), max(right, x), min(top, y), max(bottom, y)) }
            }
        }
        guard right >= left, bottom >= top else { return (nil, 0) }
        return (CGRect(x: Double(left) / scale, y: Double(top) / scale, width: Double(right + 1 - left) / scale, height: Double(bottom + 1 - top) / scale),
                ink / Double(most) / scale / scale)
    }

    /// Halfway between the white of a key and the grey around it.
    private func isKey(_ x: Int, _ y: Int) -> Bool {
        let at = (y * width + x) * 4
        return bytes[at] > 240 && bytes[at + 1] > 240 && bytes[at + 2] > 242
    }

    private func runs(_ y: Int, longerThan least: Double) -> [(from: Int, to: Int)] {
        var runs: [(Int, Int)] = [], start: Int?
        for x in 0...width {
            let key = x < width && isKey(x, y)
            if key, start == nil { start = x }
            if !key, let from = start {
                // A letter's stroke can cross the line, the top of a large f for 5 points; the keys are 7 apart there.
                let next = (x..<min(width, x + Int(5.5 * scale))).first { isKey($0, y) }
                if next != nil { continue }
                if Double(x - from) > least * scale { runs.append((from, x)) }
                start = nil
            }
        }
        return runs
    }

    /// Above the letters, where a key is plain from side to side.
    private func line(_ band: (top: Int, bottom: Int)) -> Int { band.top + Int(Double(band.bottom - band.top) * 0.14) }

    /// The lowest four bands of keys, top to bottom, each from left to right.
    func keyRows() -> [[CGRect]] {
        var bands: [(top: Int, bottom: Int)] = [], bottom: Int?
        for y in stride(from: height - 1, through: height / 3, by: -1) {
            let hasKeys = !runs(y, longerThan: 5).isEmpty
            if hasKeys, bottom == nil { bottom = y }
            if !hasKeys, let end = bottom {
                let band = (top: y + 1, bottom: end)
                // The white in the corners of the screen, below the keyboard, is not a row.
                if (20...60).contains(Double(end - y) / scale), runs(line(band), longerThan: 15).count >= 3 { bands.append(band) }
                bottom = nil
                if bands.count == 4 { break }
            }
        }
        return bands.reversed().map { band in
            let line = line(band)
            return runs(line, longerThan: 15).map { run in
                // Near its left side a key is plain from top to bottom.
                let column = run.from + Int(6 * scale)
                var top = line, bottom = band.bottom
                while top > 0, isKey(column, top - 1) { top -= 1 }
                while bottom > line, !isKey(column, bottom) { bottom -= 1 }
                return CGRect(x: Double(run.from) / scale, y: Double(top) / scale, width: Double(run.to - run.from) / scale, height: Double(bottom + 1 - top) / scale)
            }
        }
    }
}
