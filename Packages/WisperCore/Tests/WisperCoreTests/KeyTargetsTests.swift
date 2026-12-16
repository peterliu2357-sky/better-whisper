import Foundation
import Testing
@testable import WisperCore

/// The letters of the closed iPhone Duo, 46 points apart and 56 from row to row, as KeysView arranges them.
private let keys: [KeyTargets.Key] = {
    var keys: [KeyTargets.Key] = []
    let tops: [CGFloat] = [-50, 59.17, 111.17, 160.67, 300]
    for (row, (letters, left)) in [("qwertyuiop", 6.5), ("asdfghjkl", 29.5), ("zxcvbnm", 75.5)].enumerated() {
        for (index, letter) in letters.enumerated() {
            let x = CGFloat(left) + CGFloat(index) * 45.9
            keys.append(.init(.character(String(letter)), cell: CGRect(x: x - 3, y: tops[row], width: 45.9, height: tops[row + 1] - tops[row]),
                              face: CGRect(x: x, y: 4 + CGFloat(row) * 56, width: 39.9, height: 44.67))!)
        }
    }
    keys.append(.init(.space, cell: CGRect(x: 49, y: 160.67, width: 344, height: 140), face: CGRect(x: 52, y: 172, width: 338, height: 44.67))!)
    return keys
}()

private func key(_ letter: Character) -> KeyTargets.Key { keys.first { $0.symbol == (letter == " " ? 26 : Int(letter.asciiValue!) - 97) }! }
private func name(_ key: KeyTargets.Key) -> Character { key.symbol == 26 ? " " : Character(UnicodeScalar(UInt8(key.symbol + 97))) }
private func typed(_ x: CGFloat, _ y: CGFloat, after word: String, with targets: inout KeyTargets) -> Character? {
    guard let cell = keys.first(where: { $0.cell.contains(CGPoint(x: x, y: y)) }) else { return nil }
    return name(targets.key(at: CGPoint(x: x, y: y), in: cell, among: keys, after: word))
}

@Suite struct KeyTargetsTests {
    /// Where the system keyboard's borders were measured to move to, in points from the middle between two keys.
    /// They were measured in steps of 3 points, and ours may be one step off.
    @Test(arguments: [
        ("e", "r", "th", 4.5, 7.5), ("e", "r", "fo", -7.5, -7.5), ("w", "e", "th", -7.5, -7.5), ("w", "e", "ho", 7.5, 7.5),
        ("u", "i", "q", 7.5, 7.5), ("u", "i", "th", -7.5, -7.5), ("y", "u", "q", -7.5, -7.5), ("y", "u", "the", 7.5, 7.5),
        ("g", "h", "t", -7.5, -7.5), ("g", "h", "n", -4.5, 1.5), ("o", "p", "t", 7.5, 7.5), ("o", "p", "hel", -7.5, -7.5),
        // At the start of a word: where the first letters differ most in how common they are.
        ("q", "w", "", -7.5, -7.5), ("t", "y", "", 7.5, 7.5), ("u", "i", "", -4.5, -4.5), ("h", "j", "", 4.5, 4.5),
        ("k", "l", "", -7.5, -4.5), ("x", "c", "", -7.5, -7.5), ("c", "v", "", 7.5, 7.5), ("v", "b", "", -4.5, -4.5),
        ("a", "s", "th", 7.5, 7.5), ("a", "s", "i", -7.5, -7.5), ("n", "m", "a", 7.5, 7.5), ("n", "m", "fro", -7.5, -4.5),
    ] as [(Character, Character, String, Double, Double)])
    func bordersMoveAsTheSystemKeyboardsDo(left: Character, right: Character, word: String, from: Double, to: Double) {
        var targets = KeyTargets()
        let middle = (key(left).face.midX + key(right).face.midX) / 2, y = key(left).face.midY
        // The border is where the right key begins.
        let border = stride(from: -20.0, through: 20, by: 0.25).first { typed(middle + $0, y, after: word, with: &targets) == right }!
        #expect(border >= from - 3 && border <= to + 3, "\(left)|\(right) after \(word): \(border)")
    }

    @Test func aTapNearTheMiddleOfAKeyAlwaysTypesIt() {
        var targets = KeyTargets()
        for word in ["", "q", "th", "the", "fro", "hel", "an", "xz", "zzz", "wha", "i", "ther"] {
            for key in keys where key.symbol != 26 {
                for angle in stride(from: 0.0, to: 2 * .pi, by: .pi / 12) {
                    for radius in [0, 7, 14.9] {
                        let at = typed(key.face.midX + radius * cos(angle), key.face.midY + radius * sin(angle), after: word, with: &targets)
                        #expect(at == name(key), "\(name(key)) after \(word), \(radius) points from its middle")
                    }
                }
            }
        }
    }

    /// Whatever was typed, no key takes a tap that is further into another than the measured limits.
    @Test func noBorderMovesFurtherThanMeasured() {
        var targets = KeyTargets()
        for word in ["", "q", "th", "the", "fro", "hel", "an", "xz", "qqq", "wha"] {
            for x in stride(from: 4.0, to: 455, by: 1.5) {
                for y in stride(from: 1.0, to: 215, by: 1.5) {
                    guard let letter = typed(x, y, after: word, with: &targets) else { continue }
                    let cell = key(letter).cell
                    #expect(cell.insetBy(dx: -7.5, dy: -12).contains(CGPoint(x: x, y: y)), "\(letter) after \(word) at \(x), \(y)")
                }
            }
        }
    }

    /// Missing spaces are worse than extra ones: no letter reaches into the space bar as it is drawn.
    @Test func noLetterTakesTheDrawnSpaceBar() {
        var targets = KeyTargets()
        let space = key(" ").face
        for word in ["", "i", "th", "a", "fro", "s", "whe", "xz", "the"] {
            for x in stride(from: space.minX + 1, to: space.maxX, by: 2) {
                for y in stride(from: space.minY, to: space.maxY, by: 2) {
                    #expect(typed(x, y, after: word, with: &targets) == " ", "after \(word) at \(x), \(y)")
                }
            }
        }
    }

    @Test func theWordIsWhatWasTypedSinceTheLastSpace() {
        #expect(LetterOdds.word(in: "Hello Wor") == "wor")
        #expect(LetterOdds.word(in: "Hello ") == "")
        #expect(LetterOdds.word(in: "Hello\n") == "")
        #expect(LetterOdds.word(in: "(hel") == "hel")
        #expect(LetterOdds.word(in: "我今天有一个meet") == "meet")
        for text in ["", "don't", "don\u{2019}", "room 4", "4th", "我", "@pet", "end."] {
            #expect(LetterOdds.word(in: text) == nil, "\(text)")
        }
    }

    @Test func theOddsAreShares() {
        let odds = LetterOdds()
        for word in ["", "th", "zzzz", "q"] {
            let sum = odds.logarithms(after: word).map { exp($0) }.reduce(0, +)
            #expect(abs(sum - 1) < 0.001)
        }
    }
}
