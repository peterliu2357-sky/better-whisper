import SwiftUI
import UIKit

/// A bare text field for the end-to-end tests. Unlike another app's field it can say which keyboard it wants,
/// so both keyboards can be compared however the phone is held. It is never part of BetterWisper.
@main struct KeyboardFieldApp: App {
    var body: some Scene {
        WindowGroup { Field().frame(height: 60).padding(.top, 40).frame(maxHeight: .infinity, alignment: .top) }
    }
}

private let environment = ProcessInfo.processInfo.environment

private struct Field: UIViewRepresentable {
    func makeUIView(context: Context) -> KeyboardField { KeyboardField() }
    func updateUIView(_ view: KeyboardField, context: Context) {}
}

private final class KeyboardField: UITextView {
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
            smartQuotesType = .no
            smartDashesType = .no
        }
        if let type = Int(environment["FIELD_TYPE"] ?? "") { keyboardType = UIKeyboardType(rawValue: type) ?? .default }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.becomeFirstResponder() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not from a nib") }

    override var textInputMode: UITextInputMode? {
        let wanted = environment["FIELD_KEYBOARD"] ?? "en_US"
        return UITextInputMode.activeInputModes.first { ($0.value(forKey: "identifier") as? String)?.hasPrefix(wanted) == true } ?? super.textInputMode
    }
}
