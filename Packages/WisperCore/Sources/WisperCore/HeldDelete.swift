import Foundation

/// What a held delete key does, as measured on the system keyboard (docs/evidence/key-geometry): one character when
/// the finger goes down, twenty more one at a time, then two words at a time.
public enum DeleteHold {
    /// Seconds from one step to the next. Step 0 is the finger going down.
    public static func wait(after step: Int) -> TimeInterval {
        switch step {
        case 0: 0.59
        case ..<21: 0.1
        default: 0.35
        }
    }

    /// How many words a step takes; none means a single character.
    public static func words(at step: Int) -> Int { step < 21 ? 0 : 2 }
}

/// How many characters a held delete key removes as one word, as on the system keyboard: the word before the cursor
/// with the punctuation and the spaces after it. Punctuation that follows a space goes alone, and so does every emoji.
public func wordLength(before text: String) -> Int {
    let characters = Array(text.suffix(200))
    var start = characters.count
    func goBack(while matches: (Character) -> Bool) {
        while start > 0, matches(characters[start - 1]) { start -= 1 }
    }
    goBack { $0.isWhitespace }
    let end = start
    if start > 0, characters[start - 1].isEmoji { return characters.count - start + 1 }
    goBack { !$0.isWhitespace && !$0.isWordPart && !$0.isEmoji }
    guard start > 0, characters[start - 1].isWordPart else { return max(1, characters.count - start, characters.count - end) }

    if characters[start - 1].isASCII || !characters[start - 1].isIdeographic {
        while start > 0 {
            let character = characters[start - 1]
            if character.isWordPart, !character.isIdeographic { start -= 1; continue }
            // "don't", "3.5" and "1,000" are one word, "e.g." and "4:30" are two.
            guard start > 1, start < characters.count else { break }
            let (before, after) = (characters[start - 2], characters[start])
            let joins = "'\u{2019}".contains(character) && before.isLetter && after.isLetter && !before.isIdeographic && !after.isIdeographic
                || ".,".contains(character) && before.isNumber && after.isNumber
            guard joins else { break }
            start -= 1
        }
    } else {
        // Chinese has no spaces between words. The system's own list of words says where the last one begins.
        let last = start
        goBack { $0.isIdeographic }
        start = last - lastWordLength(String(characters[start..<last]))
    }
    return characters.count - start
}

/// The same where the field tidies up after a word that was cut out, as most do: one of the spaces before the word
/// goes with it, or the second of two line breaks.
public func wordLength(before text: String, tidyingUp: Bool) -> Int {
    let length = wordLength(before: text)
    let rest = text.dropLast(length)
    return tidyingUp && (rest.last == " " || rest.hasSuffix("\n\n")) ? length + 1 : length
}

private func lastWordLength(_ text: String) -> Int {
    let whole = text as NSString
    guard let words = CFStringTokenizerCreate(nil, whole, CFRange(location: 0, length: whole.length), kCFStringTokenizerUnitWordBoundary, nil) else { return 1 }
    CFStringTokenizerGoToTokenAtIndex(words, whole.length - 1)
    let range = CFStringTokenizerGetCurrentTokenRange(words)
    guard range.location != kCFNotFound, range.length > 0 else { return 1 }
    return max(1, whole.substring(from: range.location).count)
}

private extension Character {
    var isWordPart: Bool { isLetter || isNumber }
    /// Chinese characters and kana: letters that are written without spaces between the words.
    var isIdeographic: Bool {
        guard let scalar = unicodeScalars.first else { return false }
        return scalar.properties.isIdeographic || (0x3040...0x30FF).contains(scalar.value)
    }
    var isEmoji: Bool {
        guard let first = unicodeScalars.first else { return false }
        return first.properties.isEmojiPresentation || unicodeScalars.contains { $0.value == 0xFE0F } || (unicodeScalars.count > 1 && first.properties.isEmoji && !first.isASCII)
    }
}
