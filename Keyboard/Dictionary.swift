import UIKit
import WisperCore

/// The phone's own English dictionary, as the corrections ask for it. British spellings are right as well.
@MainActor
func phoneDictionary() -> Corrector.Words {
    let checker = UITextChecker()
    return Corrector.Words(
        has: { word in
            let all = NSRange(location: 0, length: word.utf16.count)
            return ["en_US", "en_GB"].contains { checker.rangeOfMisspelledWord(in: word, range: all, startingAt: 0, wrap: false, language: $0).location == NSNotFound }
        },
        offers: { checker.guesses(forWordRange: NSRange(location: 0, length: $0.utf16.count), in: $0, language: "en_US") ?? [] })
}
