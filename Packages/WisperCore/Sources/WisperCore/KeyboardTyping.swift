import Foundation

// The full keyboard as data and rules, without any view: which keys there are, and what a tap on
// one does to the text. The keyboard extension draws the rows and applies the edits.

public enum KeyboardLayer: String, Sendable, Equatable {
    case letters, numbers, symbols
}

public enum ShiftState: String, Sendable, Equatable {
    /// `once`: the next letter is a capital. `locked`: capitals until shift is tapped again.
    case off, once, locked
}

public enum KeyAction: Equatable, Sendable {
    /// A letter is given in lower case; shift decides how it is typed.
    case character(String)
    /// Typed as it stands, whatever shift says.
    case text(String)
    case shift
    case delete
    case layer(KeyboardLayer)
    case space
    case returnKey
}

/// The keys a field adds beside or in place of the space bar, as `UIKeyboardType` has it.
public enum FieldKeys: Sendable, Equatable {
    case plain, webAddress, email, posts, webSearch
}

public struct KeyboardKey: Equatable, Identifiable, Sendable {
    public let action: KeyAction
    /// What the key shows, and for the named keys (shift, delete, space, return) which one it is.
    public let label: String
    /// In key widths: the keyboard is ten letter keys wide.
    public let width: Double
    /// Stable per layer, for the views and for tests: "q", "shift", "layer-numbers", "symbol-0".
    public let id: String
    /// Held, it offers the endings of addresses.
    public var offersEndings = false
}

public enum KeyboardLayout {
    /// The rows of one layer, top to bottom. US English.
    public static func rows(layer: KeyboardLayer, shift: ShiftState, field: FieldKeys = .plain) -> [[KeyboardKey]] {
        let change = named(layer == .letters ? "123" : "ABC", .layer(layer == .letters ? .numbers : .letters), width: 2.5)
        // The other pages have these signs anyway. There only a search keeps its full stop, and the return key of a web
        // address is wider, as on the system keyboard.
        let adds = layer == .letters || field == .webSearch ? field : .plain
        let wide = layer == .letters ? (field == .posts ? 1 : 2.5) : (field == .webAddress ? 2 : 2.5)
        let bottom = [change] + middle(adds) + [named("return", .returnKey, width: wide)]
        switch layer {
        case .letters:
            let capital = shift != .off
            let letters = { (row: String) in
                row.map { letter -> KeyboardKey in
                    let lower = String(letter)
                    return KeyboardKey(action: .character(lower), label: capital ? lower.uppercased() : lower, width: 1, id: lower)
                }
            }
            return [
                letters("qwertyuiop"),
                letters("asdfghjkl"),
                [named("shift", .shift, width: 1.5)] + letters("zxcvbnm") + [named("delete", .delete, width: 1.5)],
                bottom,
            ]
        case .numbers:
            return [
                characters("1234567890"),
                characters("-/:;()$&@\""),
                [named("#+=", .layer(.symbols), width: 1.5)] + characters(".,?!'", width: 1.4) + [named("delete", .delete, width: 1.5)],
                bottom,
            ]
        case .symbols:
            return [
                characters("[]{}#%^*+="),
                characters("_\\|~<>€£¥•"),
                [named("123", .layer(.numbers), width: 1.5)] + characters(".,?!'", width: 1.4) + [named("delete", .delete, width: 1.5)],
                bottom,
            ]
        }
    }

    /// What is between the layer key and return.
    private static func middle(_ field: FieldKeys) -> [KeyboardKey] {
        func key(_ label: String, width: Double = 1, offersEndings: Bool = false) -> KeyboardKey {
            KeyboardKey(action: label.count == 1 ? .character(label) : .text(label), label: label, width: width, id: "field-\(label)", offersEndings: offersEndings)
        }
        func space(_ width: Double) -> KeyboardKey { named("space", .space, width: width) }
        switch field {
        case .plain: return [space(5)]
        case .webAddress: return [key(".", width: 5 / 3), key("/", width: 5 / 3), key(".com", width: 5 / 3)]
        case .email: return [space(3), key("@"), key(".", offersEndings: true)]
        case .posts: return [space(4), key("@"), key("#")]
        case .webSearch: return [space(3), key(".", width: 2, offersEndings: true)]
        }
    }

    private static func characters(_ row: String, width: Double = 1) -> [KeyboardKey] {
        row.map { KeyboardKey(action: .character(String($0)), label: String($0), width: width, id: String($0)) }
    }

    private static func named(_ label: String, _ action: KeyAction, width: Double) -> KeyboardKey {
        let id: String
        switch action {
        case .layer(let layer): id = "layer-\(layer.rawValue)"
        default: id = label
        }
        return KeyboardKey(action: action, label: label, width: width, id: id)
    }
}

/// What a text field asks of its keyboard, as `UITextAutocapitalizationType` has it.
public enum Capitalization: Sendable, Equatable {
    case none, words, sentences, allCharacters
}

public enum TextEdit: Equatable, Sendable {
    case insert(String)
    /// Characters to remove before the cursor.
    case delete(Int)
}

/// Turns taps on keys into edits of the text, and keeps what the keyboard shows in step:
/// the layer, and whether the next letter is a capital.
public struct Typing: Equatable, Sendable {
    public private(set) var layer: KeyboardLayer
    public private(set) var shift = ShiftState.off
    private var lastShiftTap: Date?
    private var lastSpaceTap: Date?
    /// A field for numbers stays on them, whatever is typed.
    private let lettersComeBack: Bool
    /// Whether anything but a space was typed since the letters were left.
    private var pageWasUsed = false

    /// Two taps this close together are a double tap.
    static let doubleTap: TimeInterval = 0.4
    /// Two spaces this close together end the sentence.
    static let doubleSpace: TimeInterval = 0.7

    public init(startingLayer: KeyboardLayer = .letters) {
        layer = startingLayer
        lettersComeBack = startingLayer == .letters
    }

    /// Where the system keyboard goes back to the letters by itself: after an apostrophe, and after a space that
    /// follows anything else typed on the same pages.
    private mutating func returnToLetters() {
        if lettersComeBack { layer = .letters }
    }

    /// The edits one tap makes. `before` is the text before the cursor, as far as the field tells.
    /// The return key is not text: what it does is the field's business, so it makes no edit here.
    public mutating func tap(_ action: KeyAction, before: String?, capitalization: Capitalization, punctuation: SmartPunctuation = .off, now: Date) -> [TextEdit] {
        let spaceBefore = lastSpaceTap
        lastSpaceTap = nil
        let shiftBefore = lastShiftTap
        lastShiftTap = nil

        switch action {
        case .shift:
            switch shift {
            case .off:
                shift = .once
                lastShiftTap = now
            case .once:
                // Only a shift the user tapped themselves becomes caps lock with a second tap.
                if let shiftBefore, now.timeIntervalSince(shiftBefore) < Self.doubleTap {
                    shift = .locked
                } else {
                    shift = .off
                }
            case .locked:
                shift = .off
            }
            return []

        case .layer(let next):
            if layer == .letters { pageWasUsed = false }
            // Back from #+= counts as well.
            if layer == .symbols, next == .numbers { pageWasUsed = true }
            layer = next
            return []

        case .returnKey:
            pageWasUsed = true
            settleShift(after: (before ?? "") + "\n", capitalization: capitalization)
            return []

        case .delete:
            pageWasUsed = true
            guard let before, !before.isEmpty else {
                // The field may not tell what is before the cursor; the delete still goes out.
                return [.delete(1)]
            }
            settleShift(after: String(before.dropLast()), capitalization: capitalization)
            return [.delete(1)]

        case .space:
            let text = before ?? ""
            if let spaceBefore, now.timeIntervalSince(spaceBefore) < Self.doubleSpace, Self.endsAWord(text) {
                if pageWasUsed { returnToLetters() }
                settleShift(after: String(text.dropLast()) + ". ", capitalization: capitalization)
                return [.delete(1), .insert(". ")]
            }
            lastSpaceTap = now
            if pageWasUsed { returnToLetters() }
            settleShift(after: text + " ", capitalization: capitalization)
            return [.insert(" ")]

        case .text(let text):
            pageWasUsed = true
            // What the apostrophe key offers while it is held does as the apostrophe does.
            if ["`", "\u{2018}", "\u{2019}"].contains(text) { returnToLetters() }
            settleShift(after: (before ?? "") + text, capitalization: capitalization)
            return [.insert(text)]

        case .character(let character):
            let typed = layer == .letters && shift != .off ? character.uppercased() : character
            pageWasUsed = true
            if character == "'" { returnToLetters() }
            var after = before ?? ""
            let edits = punctuation.edits(for: typed, after: after)
            for edit in edits {
                switch edit {
                case .insert(let text): after += text
                case .delete(let count): after.removeLast(count)
                }
            }
            settleShift(after: after, capitalization: capitalization)
            return edits
        }
    }

    /// Delete repeats while it is held, so its edits are made elsewhere. Here it only counts as typed.
    public mutating func deleteWasPressed() { pageWasUsed = true }

    /// The field's text or cursor changed by something other than these keys: a dictation arrived,
    /// the user moved the cursor, another field got the keyboard.
    public mutating func textChanged(before: String?, capitalization: Capitalization) {
        settleShift(after: before, capitalization: capitalization)
    }

    private mutating func settleShift(after text: String?, capitalization: Capitalization) {
        guard shift != .locked else { return }
        shift = Self.startsCapital(after: text, capitalization: capitalization) ? .once : .off
    }

    /// Whether a letter typed after `text` starts with a capital by itself.
    public static func startsCapital(after text: String?, capitalization: Capitalization) -> Bool {
        switch capitalization {
        case .none:
            return false
        case .allCharacters:
            return true
        case .words:
            guard let last = text?.last else { return true }
            return last.isWhitespace
        case .sentences:
            // A sentence may begin with a quote, or end with one.
            guard let text = text.map({ $0[..<($0.lastIndex { !"\u{201C}\u{2018}".contains($0) }.map($0.index(after:)) ?? $0.startIndex)] }),
                  let last = text.last else { return true }
            if last.isNewline { return true }
            guard last.isWhitespace else { return false }
            guard let ending = text.last(where: { !$0.isWhitespace && !"\u{201D}\u{2019}".contains($0) }) else { return true }
            return ".!?".contains(ending)
        }
    }

    /// "word " but not "word. " or "word  ": a second space here stands for a full stop.
    private static func endsAWord(_ text: String) -> Bool {
        guard text.last == " " else { return false }
        guard let previous = text.dropLast().last else { return false }
        return !previous.isWhitespace && !previous.isPunctuation && !previous.isSymbol
    }
}
