import UIKit
import WisperCore

/// Fields whose keys are not recorded even for a user who has typing recorded: what is typed there is a secret,
/// or as good as one.
enum SecretField {
    static func isOne(content: UITextContentType?, keyboard: UIKeyboardType?, isSecure: Bool?) -> Bool {
        if isSecure == true { return true }
        switch keyboard ?? .default {
        case .numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad: return true
        default: break
        }
        guard let content else { return false }
        if [.password, .newPassword, .oneTimeCode, .username, .creditCardNumber].contains(content) { return true }
        // The other parts of a card: its date, its code, the name on it.
        let name = content.rawValue.lowercased()
        return name.hasPrefix("cc-") || name.contains("creditcard")
    }
}

/// Keeps the keys the user has chosen to have recorded, and writes them a moment after the typing stops, on a
/// thread of its own: the recording must not change what it records.
final class StrokeRecorder {
    private let store: SharedStore
    private let queue = DispatchQueue(label: "com.peterliu.wisper.strokes", qos: .utility)
    private var waiting: [KeyStroke] = []
    private var due: DispatchWorkItem?

    init(store: SharedStore) { self.store = store }

    func add(_ stroke: KeyStroke) {
        waiting.append(stroke)
        due?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.write() }
        due = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    /// What has not been written yet never will be.
    func forget() {
        due?.cancel()
        due = nil
        waiting = []
    }

    func write() {
        due?.cancel()
        due = nil
        let strokes = waiting
        waiting = []
        guard !strokes.isEmpty else { return }
        queue.async { [store] in store.add(strokes) }
    }
}
