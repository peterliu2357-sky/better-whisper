#if DEBUG
import SwiftUI
import UIKit

/// A field for end-to-end tests that behaves like the message fields of some chat apps: it draws its
/// own text, asks for a "send" key that is off while it is empty, and never tells the keyboard that
/// its text changed. Shown on Home only when a test asks for it with `BW_TEST_QUIET_FIELD`.
struct QuietField: UIViewRepresentable {
    static let isWanted = ProcessInfo.processInfo.environment["BW_TEST_QUIET_FIELD"] != nil

    func makeUIView(context: Context) -> QuietFieldView { QuietFieldView() }
    func updateUIView(_ view: QuietFieldView, context: Context) {}
}

final class QuietFieldView: UIView, UIKeyInput {
    private var text = "" { didSet { label.text = text.isEmpty ? "Quiet field" : text; accessibilityValue = text } }
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.text = "Quiet field"
        label.textColor = .secondaryLabel
        label.frame = bounds
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(label)
        isAccessibilityElement = true
        accessibilityIdentifier = "quiet-field"
        accessibilityValue = ""
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(focus)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not from a nib") }

    override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: 44) }
    override var canBecomeFirstResponder: Bool { true }
    @objc private func focus() { becomeFirstResponder() }
    override func accessibilityActivate() -> Bool { becomeFirstResponder() }

    // The keyboard's edits arrive here, and nothing is said back to it.
    var hasText: Bool { !text.isEmpty }
    func insertText(_ inserted: String) {
        // Return sends: the message is gone.
        if inserted == "\n" { text = "" } else { text += inserted }
    }
    func deleteBackward() { if !text.isEmpty { text.removeLast() } }

    var returnKeyType: UIReturnKeyType { get { .send } set {} }
    var enablesReturnKeyAutomatically: Bool { get { true } set {} }
    var autocapitalizationType: UITextAutocapitalizationType { get { .sentences } set {} }
}
#endif
