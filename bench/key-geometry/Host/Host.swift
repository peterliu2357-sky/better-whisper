import SwiftUI
import UIKit

/// A field that writes down everything a keyboard does to it. It exists only to measure keyboards.
@main struct KeyBenchHost: App {
    var body: some Scene { WindowGroup { Field().frame(height: Double(env["BENCH_HEIGHT"] ?? "") ?? 60).padding(.top, 40).frame(maxHeight: .infinity, alignment: .top) } }
}

private let env = ProcessInfo.processInfo.environment

struct Field: UIViewRepresentable {
    func makeUIView(context: Context) -> LoggedField { LoggedField() }
    func updateUIView(_ view: LoggedField, context: Context) {}
}

final class LoggedField: UITextView, UITextViewDelegate {
    private let log = FileHandle(forWritingAtPath: env["BENCH_LOG"] ?? "/dev/null")
    /// After this long without a change the field is emptied. 0: at once.
    private let idle = Double(env["BENCH_IDLE"] ?? "0") ?? 0
    private var clearing: DispatchWorkItem?

    init() {
        super.init(frame: .zero, textContainer: nil)
        accessibilityIdentifier = "bench-field"
        backgroundColor = .secondarySystemBackground
        delegate = self
        autocapitalizationType = .none
        let assisted = env["BENCH_ASSISTED"] == "1"
        if let n = Int(env["BENCH_CAPITALS"] ?? "") { autocapitalizationType = UITextAutocapitalizationType(rawValue: n)! }
        if let n = Int(env["BENCH_TYPE"] ?? "") { keyboardType = UIKeyboardType(rawValue: n)! }
        if let n = Int(env["BENCH_RETURN"] ?? "") { returnKeyType = UIReturnKeyType(rawValue: n)! }
        if let n = Int(env["BENCH_LOOK"] ?? "") { keyboardAppearance = UIKeyboardAppearance(rawValue: n)! }
        if env["BENCH_AUTO_RETURN"] == "1" { enablesReturnKeyAutomatically = true }
        if env["BENCH_SECURE"] == "1" { isSecureTextEntry = true }
        autocorrectionType = assisted ? .yes : .no
        spellCheckingType = assisted ? .yes : .no
        inlinePredictionType = assisted ? .yes : .no
        // As a field that says nothing about itself, for seeing what the keyboard does by default.
        if env["BENCH_PLAIN"] == "1" {
            autocorrectionType = .default; spellCheckingType = .default; inlinePredictionType = .default
        } else if env["BENCH_SMART"] == "1" {
            // Quotes and dashes as by default, words left alone.
            if let n = Int(env["BENCH_QUOTES"] ?? "") { smartQuotesType = UITextSmartQuotesType(rawValue: n)! }
            if let n = Int(env["BENCH_DASHES"] ?? "") { smartDashesType = UITextSmartDashesType(rawValue: n)! }
        } else {
            smartQuotesType = .no; smartDashesType = .no; smartInsertDeleteType = .no
        }
        if let size = Double(env["BENCH_FONT"] ?? "") { font = .systemFont(ofSize: size) }
        if let text = env["BENCH_TEXT"] { self.text = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.write("modes", UITextInputMode.activeInputModes.map { $0.value(forKey: "identifier") as? String ?? "?" }.joined(separator: " "))
            self.write("focus", "")
            self.becomeFirstResponder()
            if let every = Double(env["BENCH_REFOCUS"] ?? "") { self.focusAgain(every) }
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Leaves the field and comes back to it, over and over, to see how soon the keyboard takes keys.
    private func focusAgain(_ every: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + every) {
            self.resignFirstResponder()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                self.text = ""
                self.write("focus", "")
                self.becomeFirstResponder()
                self.focusAgain(every)
            }
        }
    }

    /// Brings up the keyboard asked for, whichever was used last.
    override var textInputMode: UITextInputMode? {
        let wanted = env["BENCH_KEYBOARD"] ?? "en_US"
        return UITextInputMode.activeInputModes.first { ($0.value(forKey: "identifier") as? String)?.hasPrefix(wanted) == true } ?? super.textInputMode
    }

    private func write(_ kind: String, _ text: String) {
        let row: [String: Any] = ["t": ProcessInfo.processInfo.systemUptime, "kind": kind, "text": text]
        log?.seekToEndOfFile()
        log?.write(try! JSONSerialization.data(withJSONObject: row) + Data("\n".utf8))
    }

    override func deleteBackward() { write("delete", ""); super.deleteBackward() }

    func textView(_ view: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        if !text.isEmpty { write("insert", text) }
        return true
    }

    func textViewDidChangeSelection(_ view: UITextView) {
        guard env["BENCH_KEEP"] == "1" else { return }
        let caret = selectedTextRange.map { caretRect(for: $0.end) } ?? .zero
        write("cursor", "\(selectedRange.location)+\(selectedRange.length) at \(Int(caret.midX)),\(Int(caret.midY))")
    }

    func textViewDidChange(_ view: UITextView) {
        if env["BENCH_KEEP"] == "1" { write("text", text); return }
        clearing?.cancel()
        let work = DispatchWorkItem { [weak self] in if self?.text.isEmpty == false { self?.text = "" } }
        clearing = work
        DispatchQueue.main.asyncAfter(deadline: .now() + idle, execute: work)
    }
}
