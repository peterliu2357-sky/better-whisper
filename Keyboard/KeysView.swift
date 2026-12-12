import UIKit
import WisperCore

/// The keys under the dictation bar. One view takes every touch and decides which key it means,
/// as a keyboard must: a finger landing between two keys still types, and a second finger coming
/// down before the first has lifted types the first key at once instead of losing it.
final class KeysView: UIView {
    /// A key was typed. Delete is reported by `onDeleteDown` and `onDeleteUp` instead.
    var onTap: (KeyAction) -> Void = { _ in }
    var onDeleteDown: () -> Void = {}
    var onDeleteUp: () -> Void = {}
    /// A finger went down on a key: the moment for the click.
    var onKeyDown: () -> Void = {}

    private var rows: [[KeyboardKey]] = []
    private var keyViews: [String: KeyView] = [:]
    /// Where each key takes touches: its cell of the grid, gaps included.
    private var slots: [[(key: KeyboardKey, frame: CGRect)]] = []
    private var touches: [UITouch: Held] = [:]
    private var shift = ShiftState.off
    private var returnKey = ReturnKey.newline
    private var returnIsEnabled = true
    private let bubble = KeyBubble()

    private struct Held {
        var key: KeyboardKey
        /// Shift, the layer keys and delete act when the finger goes down, not when it lifts.
        var hasActed: Bool
    }

    /// How tall the four rows are on a screen of this size.
    static func height(screen: CGSize) -> CGFloat {
        KeyMetrics(width: screen.width, isShort: screen.width > screen.height && screen.height < 600).height
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isExclusiveTouch = false
        backgroundColor = .clear
        // The keys are the elements; the view itself is only where they are.
        isAccessibilityElement = false
        bubble.isHidden = true
        addSubview(bubble)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not from a nib") }

    func update(typing: Typing, returnKey: ReturnKey, returnIsEnabled: Bool) {
        let next = KeyboardLayout.rows(layer: typing.layer, shift: typing.shift)
        shift = typing.shift
        self.returnKey = returnKey
        self.returnIsEnabled = returnIsEnabled
        if next.map({ $0.map(\.id) }) != rows.map({ $0.map(\.id) }) {
            // Another layer: other keys.
            keyViews.values.forEach { $0.removeFromSuperview() }
            keyViews = [:]
            for key in next.joined() {
                let view = KeyView(key: key)
                view.activate = { [weak self] in self?.activate(key) }
                keyViews[key.id] = view
                insertSubview(view, belowSubview: bubble)
            }
            touches = [:]
            bubble.isHidden = true
            setNeedsLayout()
        }
        rows = next
        for key in next.joined() {
            keyViews[key.id]?.show(key, shift: shift, returnKey: returnKey, returnIsEnabled: returnIsEnabled)
        }
        accessibilityElements = next.joined().compactMap { keyViews[$0.id] }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !rows.isEmpty, bounds.width > 0 else { return }
        // iOS gives a keyboard less than the screen's width on some iPhones: a few points less on the
        // iPhone Duo's outer screen, a sixth less on its inner one. The system keyboard's keys are
        // measured from the screen's edges, so these are too.
        let screen = (window?.screen ?? UIScreen.main).bounds.width
        let outset = max(0, (screen - bounds.width) / 2)
        let width = bounds.width + 2 * outset
        let metrics = KeyMetrics(width: width, isShort: bounds.height < 180)
        slots = []
        for (index, row) in rows.enumerated() {
            let y = metrics.top + CGFloat(index) * metrics.pitch
            var line: [(key: KeyboardKey, frame: CGRect)] = []
            for (key, span) in zip(row, metrics.spans(of: row, in: width)) {
                // Nothing is drawn or found outside this view: a key at the screen's edge ends where the view does.
                let left = max(0, span.lowerBound - outset), right = min(bounds.width, span.upperBound - outset)
                let frame = CGRect(x: left, y: y, width: right - left, height: metrics.keyHeight)
                // A key takes touches, and is found by assistive technology, in its cell: half of the gap to each
                // neighbour is its own, and of the gap between the rows what the system keyboard gives it.
                let cellLeft = max(0, left - metrics.gap / 2), cellRight = min(bounds.width, right + metrics.gap / 2)
                let slot = CGRect(x: cellLeft, y: y - 1, width: cellRight - cellLeft, height: metrics.pitch)
                if let view = keyViews[key.id] {
                    view.frame = slot
                    view.face.frame = frame.offsetBy(dx: -slot.minX, dy: -slot.minY)
                    view.isShort = metrics.isShort
                }
                line.append((key, slot))
            }
            slots.append(line)
        }
    }

    // MARK: Touches

    private func key(at point: CGPoint) -> KeyboardKey? {
        guard !slots.isEmpty else { return nil }
        // Above the first row or below the last still means that row: fingers are not precise.
        let line = slots.min { abs($0[0].frame.midY - point.y) < abs($1[0].frame.midY - point.y) }
        // Beside a short row, the nearest key of it.
        return line?.min { distance(point.x, to: $0.frame) < distance(point.x, to: $1.frame) }?.key
    }

    private func distance(_ x: CGFloat, to frame: CGRect) -> CGFloat {
        x < frame.minX ? frame.minX - x : (x > frame.maxX ? x - frame.maxX : 0)
    }

    override func touchesBegan(_ began: Set<UITouch>, with event: UIEvent?) {
        for touch in began {
            // Typing with two thumbs: the next finger is down before the last one is up.
            for earlier in Array(touches.keys) { lift(earlier, types: true) }
            guard let key = key(at: touch.location(in: self)) else { continue }
            onKeyDown()
            var held = Held(key: key, hasActed: false)
            switch key.action {
            case .delete:
                onDeleteDown()
                held.hasActed = true
            case .shift, .layer:
                // The layer changes under the finger; what it lifts from is no longer this key.
                touches[touch] = Held(key: key, hasActed: true)
                onTap(key.action)
                continue
            default:
                break
            }
            touches[touch] = held
            press(key, isDown: true)
        }
    }

    override func touchesMoved(_ moved: Set<UITouch>, with event: UIEvent?) {
        for touch in moved {
            guard let held = touches[touch], !held.hasActed else { continue }
            // Sliding to the neighbour before lifting types the neighbour, as on the system keyboard.
            guard let key = key(at: touch.location(in: self)), key.id != held.key.id else { continue }
            guard case .character = key.action else { continue }
            guard case .character = held.key.action else { continue }
            press(held.key, isDown: false)
            touches[touch] = Held(key: key, hasActed: false)
            press(key, isDown: true)
        }
    }

    override func touchesEnded(_ ended: Set<UITouch>, with event: UIEvent?) {
        for touch in ended { lift(touch, types: true) }
    }

    override func touchesCancelled(_ cancelled: Set<UITouch>, with event: UIEvent?) {
        for touch in cancelled { lift(touch, types: false) }
    }

    private func lift(_ touch: UITouch, types: Bool) {
        guard let held = touches.removeValue(forKey: touch) else { return }
        press(held.key, isDown: false)
        if case .delete = held.key.action {
            onDeleteUp()
        } else if types, !held.hasActed {
            onTap(held.key.action)
        }
    }

    /// VoiceOver and Switch Control activate a key without touching it.
    private func activate(_ key: KeyboardKey) {
        if case .delete = key.action {
            onDeleteDown()
            onDeleteUp()
        } else {
            onTap(key.action)
        }
    }

    private func press(_ key: KeyboardKey, isDown: Bool) {
        guard let view = keyViews[key.id] else { return }
        view.isPressed = isDown
        guard case .character = key.action, isDown else {
            if !isDown { bubble.isHidden = true }
            return
        }
        // The finger covers the key, so the letter is shown above it.
        bubble.show(view.shownLabel, above: view.convert(view.face.frame, to: self), in: bounds)
    }
}

/// One key. It is as large as its cell, the key and half of the gaps around it, which is where it takes
/// touches and where assistive technology and tests find it; the key drawn in it is its `face`.
/// Touches go to `KeysView`.
private final class KeyView: UIView {
    private let label = UILabel()
    private let icon = UIImageView()
    private var key: KeyboardKey
    var activate: () -> Void = {}
    /// The key as drawn.
    let face = UIView()
    /// The rows are low, as on a phone held sideways: the letters are smaller.
    var isShort = false { didSet { if isShort != oldValue, let shown { show(shown.key, shift: shown.shift, returnKey: shown.returnKey, returnIsEnabled: shown.enabled) } } }
    private var shown: (key: KeyboardKey, shift: ShiftState, returnKey: ReturnKey, enabled: Bool)?
    private(set) var shownLabel = ""
    private var isAccent = false
    /// The system keyboard's letters are a little heavier than regular and lighter than medium.
    private static let letterWeight = UIFont.Weight(rawValue: (UIFont.Weight.regular.rawValue + UIFont.Weight.medium.rawValue) / 2)

    var isPressed = false { didSet { paint() } }

    init(key: KeyboardKey) {
        self.key = key
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        // Measured on the system keyboard: a circular corner of 10 points, and no shadow.
        face.layer.cornerRadius = 10
        face.isUserInteractionEnabled = false
        addSubview(face)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        icon.contentMode = .center
        face.addSubview(label)
        face.addSubview(icon)
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
        accessibilityIdentifier = "key-\(key.id)"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not from a nib") }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = face.bounds.insetBy(dx: 2, dy: 0)
        icon.frame = face.bounds
    }

    override func accessibilityActivate() -> Bool {
        activate()
        return true
    }

    func show(_ key: KeyboardKey, shift: ShiftState, returnKey: ReturnKey, returnIsEnabled: Bool) {
        self.key = key
        shown = (key, shift, returnKey, returnIsEnabled)
        var text: String? = key.label
        var symbol: String?
        var name = key.label
        var value: String?
        var enabled = true
        isAccent = false
        switch key.action {
        case .character:
            // As on the system keyboard, small letters are set larger than capitals, digits and punctuation.
            let isSmallLetter = key.label.lowercased() == key.label && key.label.uppercased() != key.label
            label.font = .systemFont(ofSize: (isSmallLetter ? 26 : 24) * (isShort ? 0.85 : 1), weight: Self.letterWeight)
        case .shift:
            text = nil
            symbol = shift == .locked ? "capslock.fill" : (shift == .once ? "shift.fill" : "shift")
            name = "Shift"
            value = shift.rawValue
        case .delete:
            text = nil
            symbol = "delete.left"
            name = "Delete"
        case .space:
            // Blank, as on the system keyboard.
            text = nil
            name = "Space"
        case .returnKey:
            text = nil
            symbol = returnKey.symbol
            name = returnKey.label
            value = returnKey.rawValue
            enabled = returnIsEnabled
            isAccent = returnKey != .newline && returnIsEnabled
        case .layer(let layer):
            label.font = .systemFont(ofSize: 12.5, weight: .medium)
            name = layer == .letters ? "Letters" : (layer == .numbers ? "Numbers" : "Symbols")
        }
        label.text = text
        label.isHidden = text == nil
        icon.isHidden = symbol == nil
        if let symbol {
            icon.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: symbol == "delete.left" ? .medium : .regular))
        }
        shownLabel = text ?? ""
        accessibilityLabel = name
        accessibilityValue = value
        alpha = enabled ? 1 : 0.45
        if enabled { accessibilityTraits.remove(.notEnabled) } else { accessibilityTraits.insert(.notEnabled) }
        paint()
    }

    private func paint() {
        // Every key is the same white, as on the system keyboard since iOS 26; a pressed one darkens.
        let plain = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.22) : .white }
        let pressed = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.40) : UIColor(red: 0.74, green: 0.76, blue: 0.80, alpha: 1) }
        if isAccent {
            face.backgroundColor = isPressed ? UIColor.systemBlue.withAlphaComponent(0.7) : .systemBlue
            label.textColor = .white
            icon.tintColor = .white
        } else {
            face.backgroundColor = isPressed ? pressed : plain
            label.textColor = .label
            icon.tintColor = .label
        }
    }
}

/// The sizes of the system keyboard, measured on its screenshots: the iPhone Duo's outer screen
/// (466 points wide) for a narrow screen, its inner screen (951 points wide) for a wide one.
/// Other widths scale from these.
struct KeyMetrics {
    let isShort: Bool
    let side, gap, sideKey, punctuationInset, layerKey, bottomGap, returnKey: CGFloat
    let keyHeight, pitch, top, height: CGFloat

    init(width: CGFloat, isShort: Bool) {
        self.isShort = isShort
        if width >= 700 || isShort {
            let k = width / 951
            (side, gap, sideKey, punctuationInset) = (85 * k, 10.67 * k, 90.67 * k, 20 * k)
            (layerKey, bottomGap, returnKey) = (61.33 * k, 12.67 * k, 97.67 * k)
            (keyHeight, pitch, top, height) = isShort ? (32, 40, 3, 164) : (38.67, 51.83, 9, 207)
        } else {
            let k = width / 466
            (side, gap, sideKey, punctuationInset) = (6.67 * k, 6 * k, 53.67 * k, 10.67 * k)
            (layerKey, bottomGap, returnKey) = ((width - 2 * 6.67 * k - 9 * 6 * k) / 10, 6 * k, 63 * k)
            (keyHeight, pitch, top, height) = (45, 56, 3.67, 224)
        }
    }

    /// Where each key of a row is, from its left edge to its right.
    func spans(of row: [KeyboardKey], in width: CGFloat) -> [ClosedRange<CGFloat>] {
        let letter = (width - 2 * side - 9 * gap) / 10
        func centred(_ count: Int) -> [ClosedRange<CGFloat>] {
            let total = CGFloat(count) * letter + CGFloat(count - 1) * gap
            return (0..<count).map { index in
                let x = (width - total) / 2 + CGFloat(index) * (letter + gap)
                return x...(x + letter)
            }
        }
        guard let first = row.first, let last = row.last, row.count >= 3 else { return centred(row.count) }
        if row.contains(where: { $0.action == .space }) {
            // The layer key, space, return.
            let space = (side + layerKey + bottomGap)...(width - side - returnKey - bottomGap)
            return [side...(side + layerKey), space, (width - side - returnKey)...(width - side)]
        }
        if last.action == .delete, first.action != last.action, !isCharacter(first) {
            // Shift or a layer key, the row's own keys, delete.
            let inner = Array(row.dropFirst().dropLast())
            var middle: [ClosedRange<CGFloat>]
            if inner.allSatisfy({ $0.width == 1 }) {
                middle = centred(inner.count)
            } else {
                // The punctuation keys share what is between the two outer keys.
                let from = side + sideKey + punctuationInset, to = width - side - sideKey - punctuationInset
                let each = (to - from - CGFloat(inner.count - 1) * gap) / CGFloat(inner.count)
                middle = (0..<inner.count).map { index in
                    let x = from + CGFloat(index) * (each + gap)
                    return x...(x + each)
                }
            }
            return [side...(side + sideKey)] + middle + [(width - side - sideKey)...(width - side)]
        }
        return centred(row.count)
    }

    private func isCharacter(_ key: KeyboardKey) -> Bool {
        if case .character = key.action { return true }
        return false
    }
}

/// The letter under the finger, shown above it.
private final class KeyBubble: UIView {
    private let label = UILabel()

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.45, alpha: 1) : .white }
        layer.cornerRadius = 10
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 3
        layer.shadowOffset = CGSize(width: 0, height: 1)
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 32, weight: .regular)
        label.textColor = .label
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not from a nib") }

    func show(_ text: String, above key: CGRect, in bounds: CGRect) {
        label.text = text
        let size = CGSize(width: max(key.width * 1.5, 44), height: key.height * 1.25)
        var x = key.midX - size.width / 2
        x = min(max(x, 2), bounds.width - size.width - 2)
        frame = CGRect(x: x, y: key.minY - size.height - 2, width: size.width, height: size.height)
        label.frame = self.bounds
        isHidden = false
    }
}
