import UIKit

/// A keyboard that types what an extension can find out about its surroundings. Only for measuring.
final class ProbeKeyboard: UIInputViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let label = UILabel(); label.text = "probe"; label.frame = CGRect(x: 20, y: 20, width: 200, height: 40); view.addSubview(label)
    }
    private var done = false
    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        guard !done else { return }; done = true
        requestSupplementaryLexicon { lexicon in DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.report(lexicon) } }
    }
    private func report(_ lexicon: UILexicon) {
        var r: [String: Any] = [:]
        r["lexicon count"] = lexicon.entries.count
        r["lexicon"] = lexicon.entries.prefix(25).map { "\($0.userInput) > \($0.documentText)" }
        let checker = UITextChecker()
        r["checker languages"] = UITextChecker.availableLanguages.prefix(8).map { $0 }
        for w in ["teh", "helo", "dont", "im"] { r["guesses \(w)"] = checker.guesses(forWordRange: NSRange(location: 0, length: w.count), in: w, language: "en_US")?.prefix(5).map { $0 } ?? ["none"] }
        for w in ["wan", "th", "hel"] { r["completions \(w)"] = checker.completions(forPartialWordRange: NSRange(location: 0, length: w.count), in: w, language: "en_US")?.prefix(6).map { $0 } ?? ["none"] }
        let names = ["KeyboardAutocorrection", "KeyboardAutocapitalization", "KeyboardCapsLock", "KeyboardPeriodShortcut", "SmartPunctuationEnabled", "KeyboardAllowPaddle", "KeyboardPrediction", "keyboard-audio", "KeyboardContinuousPathEnabled"]
        for suite in ["com.apple.keyboard.preferences", "com.apple.preferences.sounds"] {
            let d = UserDefaults(suiteName: suite)
            r["settings \(suite)"] = names.map { "\($0)=\(d?.object(forKey: $0).map { "\($0)" } ?? "nil")" }
        }
        let p = textDocumentProxy
        r["traits"] = ["autocorrection \(p.autocorrectionType?.rawValue ?? -1)", "spelling \(p.spellCheckingType?.rawValue ?? -1)", "quotes \(p.smartQuotesType?.rawValue ?? -1)", "dashes \(p.smartDashesType?.rawValue ?? -1)",
                       "insertDelete \(p.smartInsertDeleteType?.rawValue ?? -1)", "type \(p.keyboardType?.rawValue ?? -1)", "appearance \(p.keyboardAppearance?.rawValue ?? -1)", "content \(p.textContentType??.rawValue ?? "nil")",
                       "needsSwitchKey \(needsInputModeSwitchKey)", "hasDictationKey \(hasDictationKey)", "fullAccess \(hasFullAccess)"]
        r["view"] = ["\(view.bounds.size)", "screen \(view.window?.screen.bounds.size ?? .zero)", "safe \(view.safeAreaInsets)"]
        p.insertText(String(data: try! JSONSerialization.data(withJSONObject: r, options: [.sortedKeys]), encoding: .utf8)!)
        // Does moving the cursor from here work, and is the text after it told?
        p.adjustTextPosition(byCharacterOffset: -5)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { p.insertText("[after the cursor: \(p.documentContextAfterInput ?? "nil")]") }
    }
}
