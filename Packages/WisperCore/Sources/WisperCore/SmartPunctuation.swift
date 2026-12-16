import Foundation

/// Curly quotes, long dashes and the ellipsis, as the system keyboard types them where the field allows it.
/// Measured case by case: docs/evidence/key-geometry.
public struct SmartPunctuation: Equatable, Sendable {
    public var quotes: Bool
    public var dashes: Bool

    public static let off = SmartPunctuation(quotes: false, dashes: false)

    public init(quotes: Bool, dashes: Bool) {
        self.quotes = quotes
        self.dashes = dashes
    }

    /// The edits for a character typed after `before`.
    func edits(for character: String, after before: String) -> [TextEdit] {
        switch character {
        case "\"" where quotes: return [.insert(Self.opens("\"", after: before) ? "\u{201C}" : "\u{201D}")]
        case "'" where quotes: return [.insert(Self.opens("'", after: before) ? "\u{2018}" : "\u{2019}")]
        case "-" where dashes:
            guard let last = before.last else { break }
            // A second hyphen makes a dash: a short one between numbers, which a third makes long.
            if last == "\u{2013}" { return [.delete(1), .insert("\u{2014}")] }
            guard last == "-" else { break }
            let isRange = before.dropLast().last?.unicodeScalars.first?.properties.generalCategory == .decimalNumber
            return [.delete(1), .insert(isRange ? "\u{2013}" : "\u{2014}")]
        case "." where dashes && before.hasSuffix(".."): return [.delete(2), .insert("\u{2026}")]
        default: break
        }
        return [.insert(character)]
    }

    private static func opens(_ quote: Character, after before: String) -> Bool {
        guard let last = before.last else { return true }
        // Inside a quote of one kind the other kind opens, and the same kind ends it.
        if last == "\u{201C}" { return quote == "'" }
        if last == "\u{2018}" { return quote == "\"" }
        return last.isWhitespace || "([{<-\u{2013}\u{2014}/=@".contains(last)
    }
}
