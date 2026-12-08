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

    static func height(isLandscape: Bool) -> CGFloat {
        (isLandscape ? 40 : 54) * 4 + 4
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
        let side: CGFloat = 3
        let unit = (bounds.width - 2 * side) / 10
        let rowHeight = (bounds.height - 4) / CGFloat(rows.count)
        let gap = CGSize(width: min(3, unit * 0.07), height: rowHeight > 46 ? 6 : 4)
        slots = []
        for (index, row) in rows.enumerated() {
            let width = row.reduce(0) { $0 + CGFloat($1.width) } * unit
            var x = (bounds.width - width) / 2
            let y = CGFloat(index) * rowHeight
            var line: [(key: KeyboardKey, frame: CGRect)] = []
            for key in row {
                let slot = CGRect(x: x, y: y, width: CGFloat(key.width) * unit, height: rowHeight)
                keyViews[key.id]?.frame = slot.insetBy(dx: gap.width, dy: gap.height)
                line.append((key, slot))
                x += slot.width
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
        bubble.show(view.shownLabel, above: view.frame, in: bounds)
    }
}

/// One key. It draws itself and is what assistive technology and tests see; touches go to `KeysView`.
private final class KeyView: UIView {
    private let label = UILabel()
    private let icon = UIImageView()
    private var key: KeyboardKey
    var activate: () -> Void = {}
    private(set) var shownLabel = ""
    private var isAccent = false

    var isPressed = false { didSet { paint() } }

    init(key: KeyboardKey) {
        self.key = key
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.cornerRadius = 5
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.3
        layer.shadowRadius = 0
        layer.shadowOffset = CGSize(width: 0, height: 1)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        icon.contentMode = .center
        addSubview(label)
        addSubview(icon)
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
        accessibilityIdentifier = "key-\(key.id)"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not from a nib") }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds.insetBy(dx: 2, dy: 0)
        icon.frame = bounds
    }

    override func accessibilityActivate() -> Bool {
        activate()
        return true
    }

    func show(_ key: KeyboardKey, shift: ShiftState, returnKey: ReturnKey, returnIsEnabled: Bool) {
        self.key = key
        var text: String? = key.label
        var symbol: String?
        var name = key.label
        var value: String?
        var enabled = true
        isAccent = false
        switch key.action {
        case .character:
            label.font = .systemFont(ofSize: 23, weight: .regular)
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
            label.font = .systemFont(ofSize: 16)
            name = "Space"
        case .returnKey:
            text = returnKey.label.lowercased()
            label.font = .systemFont(ofSize: 16)
            name = returnKey.label
            value = returnKey.rawValue
            enabled = returnIsEnabled
            isAccent = returnKey != .newline && returnIsEnabled
        case .layer(let layer):
            label.font = .systemFont(ofSize: 16)
            name = layer == .letters ? "Letters" : (layer == .numbers ? "Numbers" : "Symbols")
        }
        label.text = text
        label.isHidden = text == nil
        icon.isHidden = symbol == nil
        if let symbol {
            icon.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .regular))
        }
        shownLabel = text ?? ""
        accessibilityLabel = name
        accessibilityValue = value
        alpha = enabled ? 1 : 0.45
        if enabled { accessibilityTraits.remove(.notEnabled) } else { accessibilityTraits.insert(.notEnabled) }
        paint()
    }

    private func paint() {
        let isLetter: Bool
        switch key.action {
        case .character, .space: isLetter = true
        default: isLetter = false
        }
        let plain = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.30) : .white }
        let special = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.14) : UIColor(red: 0.67, green: 0.70, blue: 0.75, alpha: 1) }
        if isAccent {
            backgroundColor = isPressed ? UIColor.systemBlue.withAlphaComponent(0.7) : .systemBlue
            label.textColor = .white
        } else {
            // A pressed key takes the other kind's colour, as the system keyboard does.
            backgroundColor = isLetter != isPressed ? plain : special
            label.textColor = .label
        }
        icon.tintColor = .label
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
        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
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
