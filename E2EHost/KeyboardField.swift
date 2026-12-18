import SwiftUI
import UIKit

/// A bare text field for the end-to-end tests. Unlike another app's field it can say which keyboard it wants,
/// so both keyboards can be compared however the phone is held. It is never part of BetterWisper.
@main struct KeyboardFieldApp: App {
    var body: some Scene {
        WindowGroup { Field().frame(height: Double(environment["FIELD_HEIGHT"] ?? "") ?? 60).padding(.top, 40).frame(maxHeight: .infinity, alignment: .top) }
    }
}

private let environment = ProcessInfo.processInfo.environment

private struct Field: UIViewRepresentable {
    func makeUIView(context: Context) -> KeyboardField { KeyboardField() }
    func updateUIView(_ view: KeyboardField, context: Context) {}
}

private final class KeyboardField: UITextView, UITextViewDelegate {
    private var changes: [String] = []

    init() {
        super.init(frame: .zero, textContainer: nil)
        accessibilityIdentifier = "keyboard-field"
        backgroundColor = .secondarySystemBackground
        // Only what is tapped may end up in the field, unless a test asks for a field like any other.
        if environment["FIELD_ASSISTED"] != "1" {
            autocapitalizationType = .none
            autocorrectionType = .no
            spellCheckingType = .no
            inlinePredictionType = .no
            if environment["FIELD_SMART"] != "1" {
                smartQuotesType = .no
                smartDashesType = .no
            }
        }
        // What the keyboard expects next is not text.
        if environment["FIELD_INLINE"] == "0" { inlinePredictionType = .no }
        if environment["FIELD_DARK"] == "1" { keyboardAppearance = .dark }
        if environment["FIELD_TIDY"] == "0" { smartInsertDeleteType = .no }
        if let type = Int(environment["FIELD_TYPE"] ?? "") { keyboardType = UIKeyboardType(rawValue: type) ?? .default }
        if let size = Double(environment["FIELD_FONT"] ?? "") { font = .systemFont(ofSize: size) }
        text = environment["FIELD_TEXT"] ?? ""
        delegate = self
        // A test that is typing already when the keyboard starts says how many seconds to wait with the cursor, and
        // reads when the field took it and when the first letter arrived: "12.345>12.678".
        let first = Double(environment["FIELD_FIRST"] ?? "")
        DispatchQueue.main.asyncAfter(deadline: .now() + (first ?? 0.5)) {
            if first != nil { self.focusedAt = ProcessInfo.processInfo.systemUptime }
            self.becomeFirstResponder()
            if environment["FIELD_REFOCUS"] == "1" { self.focusAgain() }
        }
    }

    /// Leaves the field and comes back to it, over and over, and writes down when it got the cursor and when the first
    /// letter after that arrived: "12.345>12.678".
    private func focusAgain() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            self.resignFirstResponder()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                self.text = ""
                self.focusedAt = ProcessInfo.processInfo.systemUptime
                self.becomeFirstResponder()
                self.focusAgain()
            }
        }
    }

    private var focusedAt: TimeInterval?

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not from a nib") }

    /// When the text changed and how long it was then, for the tests to read.
    func textViewDidChange(_ textView: UITextView) {
        if environment["FIELD_REFOCUS"] == "1" || environment["FIELD_FIRST"] != nil {
            guard let began = focusedAt else { return }
            focusedAt = nil
            changes.append(String(format: "%.3f>%.3f", began, ProcessInfo.processInfo.systemUptime))
            accessibilityLabel = changes.joined(separator: " ")
            return
        }
        changes.append(String(format: "%.3f:%d", ProcessInfo.processInfo.systemUptime, text.count))
        accessibilityLabel = changes.joined(separator: " ")
    }

    override var textInputMode: UITextInputMode? {
        let wanted = environment["FIELD_KEYBOARD"] ?? "en_US"
        return UITextInputMode.activeInputModes.first { ($0.value(forKey: "identifier") as? String)?.hasPrefix(wanted) == true } ?? super.textInputMode
    }
}
