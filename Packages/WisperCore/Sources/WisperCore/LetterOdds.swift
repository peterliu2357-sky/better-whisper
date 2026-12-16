import Foundation

/// How likely each letter, or the space that ends the word, is to come next. From a small list of everyday words:
/// what follows the letters typed so far in the words that begin with them and, where few do, what follows the
/// last two letters in any word. Nothing leaves the keyboard, and nothing the user types is kept.
public struct LetterOdds: Sendable {
    /// a to z, then the space.
    static let symbols = 27
    private var afterPrefix: [String: [Float]] = [:]
    private var afterPair: [String: [Float]] = [:]
    private let none = [Float](repeating: 0, count: symbols)
    private var overall = [Float](repeating: 0, count: symbols)

    public init() { self.init(words: everydayEnglish) }

    init(words: String) {
        var seen: Set<Substring> = []
        for word in words.split(separator: " ") where seen.insert(word).inserted {
            // The common words are far more common than the rest: the n-th word is used about 1/n as often as the first.
            let weight = 1 / (Float(seen.count) + 2)
            var prefix = ""
            for symbol in word.utf8.map({ Int($0) - 97 }) + [26] {
                afterPrefix[prefix, default: none][symbol] += weight
                afterPair[String(prefix.suffix(2)), default: none][symbol] += weight
                overall[symbol] += weight
                if symbol < 26 { prefix.unicodeScalars.append(UnicodeScalar(UInt8(symbol + 97))) }
            }
        }
    }

    /// The letters of the word being typed, in lower case; empty after a space, where a word is about to begin.
    /// Nil where the words here say nothing about what comes next: in an empty field, after a digit, after the
    /// apostrophe in "don't".
    public static func word(in text: String) -> String? {
        let letters = text.reversed().prefix { $0.isASCII && $0.isLetter }
        let before = text.dropLast(letters.count).last
        if letters.isEmpty { return before?.isWhitespace == true ? "" : nil }
        if let before, before.isNumber || "'\u{2019}@_/\\".contains(before) { return nil }
        return String(letters.reversed()).lowercased()
    }

    /// The natural logarithm of each symbol's share, a to z and then space.
    public func logarithms(after word: String) -> [Float] {
        let letters = Self.share(overall)
        // Both fall back gently: the less is known, the more the less specific one counts.
        let pair = Self.mixed(afterPair[String(word.suffix(2))], letters, knownFrom: 0.01)
        let all = Self.mixed(afterPrefix[word], pair, knownFrom: 0.002)
        return all.map { log($0 * 0.98 + 0.02 / Float(Self.symbols)) }
    }

    private static func share(_ counts: [Float]) -> [Float] {
        let total = max(counts.reduce(0, +), .leastNormalMagnitude)
        return counts.map { $0 / total }
    }

    private static func mixed(_ counts: [Float]?, _ fallback: [Float], knownFrom least: Float) -> [Float] {
        guard let counts else { return fallback }
        let total = counts.reduce(0, +)
        return zip(counts, fallback).map { ($0 + least * $1) / (total + least) }
    }
}
