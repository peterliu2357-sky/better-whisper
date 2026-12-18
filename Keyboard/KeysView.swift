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
    /// The letters of the word being typed, for which the likelier next letters reach a little into their
    /// neighbours. Nil where that could only hurt, as in an address: then every border stays where it is.
    var word: () -> String? = { nil }
    /// The space bar is held: from now until the finger lifts it moves the cursor, by these many points at a time.
    var onCursorDown: () -> Void = {}
    var onCursorMoved: (CGVector, TimeInterval) -> Void = { _, _ in }
    var onCursorUp: () -> Void = {}
    /// A finger went down on a key: the moment for the click.
    var onKeyDown: () -> Void = {}
    /// Every key with the place of its finger. Nil unless the user has typing recorded.
    var onStroke: ((KeyStroke) -> Void)?
    private var strokeBefore: TimeInterval?

    /// The keys of one layer. They are made once and then only shown and hidden: making thirty views
    /// while someone is typing takes longer than the next finger does to come down.
    private final class Plane {
        var rows: [[KeyboardKey]] = []
        var keyViews: [String: KeyView] = [:]
        /// Where each key is found by assistive technology: its cell of the grid, gaps included. A finger anywhere
        /// from its left to its right means the key; which row it means is for `borders` to say.
        var slots: [[(key: KeyboardKey, frame: CGRect)]] = []
        /// Where the rows below the first begin to take touches.
        var borders: [CGFloat] = []
        /// The letters and the space bar, for telling which is meant near a border.
        var targets: [String: KeyTargets.Key] = [:]
        var allTargets: [KeyTargets.Key] = []
        /// The size of the view and the width of the screen the slots are for.
        var arrangedFor: [CGFloat] = []
    }

    private var planes: [KeyboardLayer: Plane] = [:]
    private var layerShown: KeyboardLayer?
    private var touches: [UITouch: Held] = [:]
    private var shift = ShiftState.off
    private var returnKey = ReturnKey.newline
    private var returnIsEnabled = true
    private let bubble = KeyBubble()
    private let menu = KeyMenuView()
    /// The finger a menu will open for, or is open for.
    private var menuFinger: UITouch?
    private var menuIsDue: DispatchWorkItem?
    private var patience = MenuPatience()
    /// The finger that moves the cursor, or will when it has been held for long enough; and where it was last.
    private var cursorFinger: UITouch?
    private var cursorIsDue: DispatchWorkItem?
    private var cursorFrom: (point: CGPoint, at: TimeInterval)?
    private var movesCursor = false
    /// The keys the field adds, and the endings of addresses its menus offer.
    private var field = FieldKeys.plain
    var endings = WebEndings(region: nil, languages: [])
    /// Made with the layers, before anyone types: it reads its words then.
    private var targets: KeyTargets?

    private struct Held {
        var key: KeyboardKey
        /// The key as drawn. Its layer may be gone by the time the finger lifts.
        var view: KeyView?
        /// Shift, the layer keys and delete act when the finger goes down, not when it lifts.
        var hasActed: Bool
        /// Where the finger was when it came to mean this key.
        var from: CGPoint
        /// For the record of typing: where and when the finger came down, and the key the fixed grid has there.
        var landed: (point: CGPoint, at: TimeInterval, grid: String)?
    }

    /// How tall the four rows are on a screen of this size.
    static func height(screen: CGSize) -> CGFloat {
        KeyMetrics(width: screen.width, isShort: screen.width > screen.height && screen.height < 600).height
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isExclusiveTouch = false
        // iOS gives a keyboard no touches where it has drawn nothing at all, so with a clear background every
        // finger that lands between two keys is lost. This cannot be seen, and counts as drawn.
        backgroundColor = UIColor(white: 1, alpha: 0.005)
        // The keys are the elements; the view itself is only where they are.
        isAccessibilityElement = false
        bubble.isHidden = true
        addSubview(bubble)
        addSubview(menu)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not from a nib") }

    func update(typing: Typing, returnKey: ReturnKey, returnIsEnabled: Bool, field: FieldKeys = .plain) {
        if field != self.field {
            // Another field: its bottom row is another one on every layer.
            self.field = field
            closeMenu()
            planes.values.forEach { $0.keyViews.values.forEach { $0.removeFromSuperview() } }
            planes = [:]
            layerShown = nil
            if targets != nil { DispatchQueue.main.async { [weak self] in self?.prepareLayers() } }
        }
        let layerChanged = layerShown != typing.layer
        let shiftChanged = shift != typing.shift
        let returnChanged = self.returnKey != returnKey || self.returnIsEnabled != returnIsEnabled
        guard layerChanged || shiftChanged || returnChanged else { return }
        shift = typing.shift
        self.returnKey = returnKey
        self.returnIsEnabled = returnIsEnabled
        let plane = plane(typing.layer)
        if layerChanged {
            // Fingers that are down keep their key: it was typed on the layer they landed on.
            if let layerShown { planes[layerShown]?.keyViews.values.forEach { $0.isHidden = true } }
            layerShown = typing.layer
            bubble.isHidden = true
            plane.keyViews.values.forEach { $0.isHidden = false }
        }
        refresh(plane)
        if layerChanged {
            // Now, not at the next drawing: a finger may come down before that.
            arrange(plane)
            accessibilityElements = plane.rows.joined().compactMap { plane.keyViews[$0.id] }
        }
    }

    /// Makes the layers that are not on screen, so that going to one costs nothing while typing.
    func prepareLayers() {
        for layer in [KeyboardLayer.letters, .numbers, .symbols] { prepareLayer(layer) }
    }

    /// One of them: each takes long enough that a key pressed meanwhile would wait for all three.
    func prepareLayer(_ layer: KeyboardLayer) {
        if targets == nil { targets = KeyTargets() }
        guard planes[layer] == nil else { return }
        let plane = plane(layer)
        refresh(plane)
        arrange(plane)
    }

    private func plane(_ layer: KeyboardLayer) -> Plane {
        if let plane = planes[layer] { return plane }
        let plane = Plane()
        plane.rows = KeyboardLayout.rows(layer: layer, shift: shift, field: field)
        for key in plane.rows.joined() {
            let view = KeyView(key: key)
            view.isHidden = true
            view.activate = { [weak self] in self?.activate(key) }
            plane.keyViews[key.id] = view
            insertSubview(view, belowSubview: bubble)
        }
        planes[layer] = plane
        return plane
    }

    /// Brings the keys of a layer up to date with shift and the return key. A key that stays the same is left alone.
    private func refresh(_ plane: Plane) {
        guard let layer = planes.first(where: { $0.value === plane })?.key else { return }
        if layer == .letters { plane.rows = KeyboardLayout.rows(layer: layer, shift: shift, field: field) }
        for key in plane.rows.joined() {
            plane.keyViews[key.id]?.show(KeyFace(key: key, shift: shift, returnKey: returnKey, returnIsEnabled: returnIsEnabled))
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Another size: every layer is arranged again when it is shown.
        if let layerShown, let plane = planes[layerShown] { arrange(plane) }
    }

    private func arrange(_ plane: Plane) {
        // iOS gives a keyboard less than the screen's width on some iPhones: a few points less on the
        // iPhone Duo's outer screen, a sixth less on its inner one. The system keyboard's keys are
        // measured from the screen's edges, so these are too.
        let screen = (window?.screen ?? UIScreen.main).bounds.width
        guard bounds.width > 0, plane.arrangedFor != [bounds.width, bounds.height, screen] else { return }
        plane.arrangedFor = [bounds.width, bounds.height, screen]
        let outset = max(0, (screen - bounds.width) / 2)
        let width = bounds.width + 2 * outset
        let metrics = KeyMetrics(width: width, isShort: bounds.height < 180)
        plane.slots = []
        plane.targets = [:]
        plane.borders = metrics.borders
        (bubble.height, bubble.scale) = (metrics.popUpHeight, metrics.popUpLetter)
        // Keys begin and end on whole pixels, as the system keyboard's do, so that their edges are sharp.
        let scale = max(1, traitCollection.displayScale)
        func sharp(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
        for (index, row) in plane.rows.enumerated() {
            let y = metrics.top + CGFloat(index) * metrics.pitch
            var line: [(key: KeyboardKey, frame: CGRect)] = []
            for (key, span) in zip(row, metrics.spans(of: row, in: width)) {
                // Nothing is drawn or found outside this view: a key at the screen's edge ends where the view does.
                let left = max(0, sharp(span.lowerBound - outset)), right = min(bounds.width, sharp(span.upperBound - outset))
                let frame = CGRect(x: left, y: sharp(y), width: right - left, height: sharp(y + metrics.keyHeight) - sharp(y))
                // Half of the gap to each neighbour is the key's own. Up and down the cell is what the system
                // keyboard reports to assistive technology, which is not quite where it takes touches.
                let cellLeft = max(0, left - metrics.gap / 2), cellRight = min(bounds.width, right + metrics.gap / 2)
                let slot = CGRect(x: cellLeft, y: y - 1, width: cellRight - cellLeft, height: metrics.pitch)
                if let view = plane.keyViews[key.id] {
                    view.frame = slot
                    view.face.frame = frame.offsetBy(dx: -slot.minX, dy: -slot.minY)
                    view.fit = metrics.labels
                    view.face.layer.cornerRadius = metrics.corner
                }
                line.append((key, slot))
                if plane === planes[.letters] {
                    // The first row takes what is above it, and the last what is below.
                    let from = index == 0 ? -metrics.pitch : metrics.borders[index - 1]
                    let to = index < metrics.borders.count ? metrics.borders[index] : bounds.height + metrics.pitch
                    plane.targets[key.id] = KeyTargets.Key(key.action, cell: CGRect(x: cellLeft, y: from, width: cellRight - cellLeft, height: to - from), face: frame)
                }
            }
            plane.slots.append(line)
        }
        plane.allTargets = Array(plane.targets.values)
    }

    // MARK: Touches

    private func key(at point: CGPoint) -> KeyboardKey? {
        let key = gridKey(at: point)
        guard let layerShown, layerShown == .letters, let plane = planes[layerShown], let key, let target = plane.targets[key.id], let word = word(),
              let meant = targets?.key(at: point, in: target, among: plane.allTargets, after: word), meant.symbol != target.symbol else { return key }
        return plane.rows.joined().first { plane.targets[$0.id]?.symbol == meant.symbol }
    }

    /// The key whose cell this is, whatever was typed before.
    private func gridKey(at point: CGPoint) -> KeyboardKey? {
        guard let layerShown, let plane = planes[layerShown], !plane.slots.isEmpty else { return nil }
        // Above the first row or below the last still means that row: fingers are not precise.
        let row = plane.borders.filter { $0 <= point.y }.count
        // Beside a short row, the nearest key of it.
        return plane.slots[min(row, plane.slots.count - 1)].min { distance(point.x, to: $0.frame) < distance(point.x, to: $1.frame) }?.key
    }

    private func distance(_ x: CGFloat, to frame: CGRect) -> CGFloat {
        x < frame.minX ? frame.minX - x : (x > frame.maxX ? x - frame.maxX : 0)
    }

    override func touchesBegan(_ began: Set<UITouch>, with event: UIEvent?) {
        // Two fingers reported at once still came down one after the other.
        for touch in began.count > 1 ? began.sorted(by: { $0.timestamp < $1.timestamp }) : Array(began) {
            let start = TypingProbe.now()
            // The keys are blank, so another finger does not mean any of them.
            if movesCursor { continue }
            // Typing with two thumbs: the next finger is down before the last one is up.
            for earlier in Array(touches.keys) { lift(earlier, types: true) }
            let point = touch.location(in: self)
            guard let key = key(at: point) else { continue }
            defer { TypingProbe.add("down", key.id, start - touch.timestamp, TypingProbe.now() - start) }
            var held = Held(key: key, view: keyView(key), hasActed: false, from: point)
            if onStroke != nil { held.landed = (point, touch.timestamp, gridKey(at: point)?.id ?? key.id) }
            switch key.action {
            case .delete:
                held.hasActed = true
                touches[touch] = held
                press(held)
                onDeleteDown()
                patience.pressed(.delete, shift: shift)
            case .shift, .layer:
                // The layer changes under the finger; what it lifts from is no longer this key.
                held.hasActed = true
                touches[touch] = held
                onTap(key.action)
                patience.pressed(key.action, shift: shift)
                // As on the system keyboard, only a shift that is now on shows the press. The other page shows none.
                if key.action == .shift, shift != .off { held.view?.press() }
            default:
                touches[touch] = held
                press(held)
                if key.action == .space { cursorComes(for: touch) } else { menuComes(for: touch, on: held) }
            }
            onKeyDown()
        }
    }

    override func touchesMoved(_ moved: Set<UITouch>, with event: UIEvent?) {
        for touch in moved {
            if touch == cursorFinger {
                moveCursor(touch)
                if movesCursor { continue }
            }
            if touch == menuFinger, menu.menu != nil, let view = touches[touch]?.view {
                menu.follow(touch.location(in: self), from: frameOfKey(view))
                continue
            }
            guard let held = touches[touch], !held.hasActed else { continue }
            // As on the system keyboard, the key is the one the finger landed on. A thumb rolls a little as it lifts,
            // and that means nothing; only a finger that goes well away from there means the key it is on by then.
            let point = touch.location(in: self)
            guard max(abs(point.x - held.from.x), abs(point.y - held.from.y)) >= Self.slide else { continue }
            guard let key = key(at: point), key.id != held.key.id, isCharacter(key) || key.action == .space, isCharacter(held.key) || held.key.action == .space else { continue }
            held.view?.release(now: true)
            var next = Held(key: key, view: keyView(key), hasActed: false, from: point)
            if let landed = held.landed { next.landed = (landed.point, landed.at, gridKey(at: point)?.id ?? key.id) }
            touches[touch] = next
            press(next)
            if key.action == .space { closeMenu() } else { menuComes(for: touch, on: next) }
        }
    }

    /// How far a finger goes, across or up and down, before it can mean another key. Measured on the system keyboard:
    /// 17.5 points is not enough and 18 is, however long the finger is down.
    private static let slide: CGFloat = 18

    private func isCharacter(_ key: KeyboardKey) -> Bool {
        switch key.action {
        case .character, .text: true
        default: false
        }
    }

    // MARK: The space bar as a trackpad

    /// How long the space bar is held, and how far the finger may stray meanwhile. Measured on the system keyboard.
    private static let cursorDelay: TimeInterval = 0.375, stillness: CGFloat = 17

    private func cursorComes(for touch: UITouch) {
        closeMenu()
        cursorFinger = touch
        cursorFrom = (touch.location(in: self), touch.timestamp)
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.cursorFinger == touch, let held = self.touches[touch] else { return }
            self.movesCursor = true
            self.cursorFrom = (touch.location(in: self), touch.timestamp)
            held.view?.release(now: true)
            self.showBlank(true)
            self.onCursorDown()
        }
        cursorIsDue = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.cursorDelay, execute: work)
    }

    private func moveCursor(_ touch: UITouch) {
        guard let from = cursorFrom else { return }
        let point = touch.location(in: self)
        let way = CGVector(dx: point.x - from.point.x, dy: point.y - from.point.y)
        if movesCursor {
            onCursorMoved(way, touch.timestamp - from.at)
            cursorFrom = (point, touch.timestamp)
        } else if hypot(way.dx, way.dy) > Self.stillness {
            // Not a finger that is being held.
            leaveCursor()
        }
    }

    private func leaveCursor() {
        cursorIsDue?.cancel()
        cursorIsDue = nil
        cursorFinger = nil
        cursorFrom = nil
        guard movesCursor else { return }
        movesCursor = false
        showBlank(false)
        onCursorUp()
    }

    /// The keys show nothing while they are a trackpad.
    private func showBlank(_ isBlank: Bool) {
        let views = planes.values.flatMap(\.keyViews.values)
        UIView.animate(withDuration: 0.15, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            for view in views { view.isBlank = isBlank }
        }
    }

    // MARK: Menus

    private func frameOfKey(_ view: KeyView) -> CGRect { view.convert(view.face.frame, to: self) }

    /// Two full stops are wider than the system keyboard's. What comes up above them is as if they were not.
    private func frameOnSystemKeyboard(_ key: KeyboardKey, _ view: KeyView) -> CGRect {
        var frame = frameOfKey(view)
        guard key.id == "field-.", let layerShown, let keys = planes[layerShown]?.keyViews else { return frame }
        if field == .webAddress, let like = keys["field-/"] {
            let wide = like.face.frame.width
            frame = CGRect(x: frame.maxX - wide, y: frame.minY, width: wide, height: frame.height)
        } else if field == .webSearch, let like = keys.first(where: { $0.key.hasPrefix("layer-") && $0.value.frame.minY == view.frame.minY })?.value {
            frame.size.width = like.face.frame.width
        }
        return frame
    }

    /// A key that is held for a while offers what else it can type.
    private func menuComes(for touch: UITouch, on held: Held) {
        closeMenu()
        guard let offered = KeyMenu.held(held.key, shift: shift, endings: endings), let view = held.view else { return }
        menuFinger = touch
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.menuFinger == touch, self.touches[touch]?.key == held.key else { return }
            self.bubble.isHidden = true
            // From edge to edge, or a little beyond the letters where these are far from the edge.
            let letters = self.layerShown.flatMap { self.planes[$0]?.slots.first } ?? []
            let margin = letters.first.map { $0.frame.minX > 30 ? 7 : $0.frame.minX } ?? 0
            self.menu.show(offered, above: self.frameOnSystemKeyboard(held.key, view), isSmall: held.key.width != 5 / 3,
                           left: (letters.first?.frame.minX ?? 0) - margin, right: (letters.last?.frame.maxX ?? self.bounds.width) + margin, top: self.highest, edge: self.edge(of: offered, on: held.key))
        }
        menuIsDue = work
        DispatchQueue.main.asyncAfter(deadline: .now() + patience.delay(for: held.key.action), execute: work)
    }

    /// Only in the rows that go from side to side.
    private func edge(of menu: KeyMenu, on key: KeyboardKey) -> KeyMenu.Edge? {
        guard let slots = layerShown.flatMap({ planes[$0]?.slots }), let first = slots.first,
              let row = slots.first(where: { $0.contains { $0.key.id == key.id } }), row.count == first.count,
              let column = row.firstIndex(where: { $0.key.id == key.id }) else { return nil }
        return menu.edge(before: column, after: row.count - 1 - column)
    }

    private func closeMenu() {
        menuIsDue?.cancel()
        menuIsDue = nil
        menuFinger = nil
        menu.hide()
    }

    override func touchesEnded(_ ended: Set<UITouch>, with event: UIEvent?) {
        for touch in ended { lift(touch, types: true) }
    }

    override func touchesCancelled(_ cancelled: Set<UITouch>, with event: UIEvent?) {
        for touch in cancelled { lift(touch, types: false) }
    }

    private func lift(_ touch: UITouch, types: Bool) {
        guard let held = touches.removeValue(forKey: touch) else { return }
        let start = TypingProbe.now()
        if touch == cursorFinger {
            let moved = movesCursor
            leaveCursor()
            // The space was not meant.
            if moved { return }
        }
        defer { TypingProbe.add(types ? "type" : "cancelled", held.key.id, 0, TypingProbe.now() - start) }
        // The key itself is typed like any tap on it, with all that follows from that.
        let choice = touch == menuFinger && !(menu.isOnFirst && KeyMenu.startsWithItself(held.key)) ? menu.text : nil
        if touch == menuFinger { closeMenu() }
        // The text first, what the keyboard looks like after it.
        if case .delete = held.key.action {
            onDeleteUp()
        } else if types, !held.hasActed {
            onTap(choice.map { .text($0) } ?? held.key.action)
            patience.pressed(held.key.action, shift: shift)
        }
        held.view?.release(now: false)
        bubble.leave()
        if types { tell(held, touch) }
    }

    private func tell(_ held: Held, _ touch: UITouch) {
        guard let onStroke, let landed = held.landed, let view = held.view else { return }
        let face = frameOfKey(view), up = touch.location(in: self)
        func fromMiddle(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x - face.midX, y: point.y - face.midY) }
        onStroke(KeyStroke(key: held.key.id, grid: landed.grid, down: fromMiddle(landed.point), up: fromMiddle(up),
                           since: strokeBefore.map { landed.at - $0 }, held: max(0, touch.timestamp - landed.at)))
        strokeBefore = landed.at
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

    private func keyView(_ key: KeyboardKey) -> KeyView? {
        layerShown.flatMap { planes[$0]?.keyViews[key.id] }
    }

    private func press(_ held: Held) {
        guard let view = held.view else { return }
        view.press()
        guard isCharacter(held.key) else {
            bubble.isHidden = true
            return
        }
        // The finger covers the key, so the letter is shown above it.
        bubble.show(view.shownLabel, above: frameOnSystemKeyboard(held.key, view), in: bounds, top: highest)
    }

    /// The top of the whole keyboard, the dictation bar included. iOS cuts off what is drawn above it.
    private var highest: CGFloat {
        var next: UIResponder? = self
        while let responder = next {
            if let keyboard = responder as? UIInputViewController { return convert(CGPoint.zero, from: keyboard.view).y }
            next = responder.next
        }
        return -.greatestFiniteMagnitude
    }
}

/// A tap can be over before the screen has been drawn once. What it pressed stays visible this long,
/// so that the eye gets its answer to every key.
private let shortestPress: CFTimeInterval = 0.05

/// Everything that decides how a key looks.
private struct KeyFace: Equatable {
    let key: KeyboardKey
    /// Nil where it makes no difference.
    let shift: ShiftState?
    let returnKey: ReturnKey?
    let returnIsEnabled: Bool

    init(key: KeyboardKey, shift: ShiftState, returnKey: ReturnKey, returnIsEnabled: Bool) {
        self.key = key
        self.shift = key.action == .shift ? shift : nil
        self.returnKey = key.action == .returnKey ? returnKey : nil
        self.returnIsEnabled = key.action == .returnKey ? returnIsEnabled : true
    }
}

/// How the labels change with the way the phone is held. Measured on the system keyboard.
struct LabelFit: Equatable {
    enum Way: Int { case closedUpright, closedSideways, openUpright, openSideways }
    var way = Way.closedUpright
    /// Their size next to that on the closed iPhone Duo held upright; that of 123 and ABC in the bottom row.
    var scale: CGFloat = 1, layerScale: CGFloat = 1
    /// How much lower they are.
    var drop: CGFloat = 0
    /// The full stop and the comma grow less than the rest, and have a height of their own.
    var dots: CGFloat = 1, dotDrop: CGFloat = 0
    /// How far the delete icon is right of and below the middle of its key, and shift left of it and below; and return.
    var icon = CGPoint.zero, returnDrop: CGFloat = 0
}

/// How a letter, digit or sign is set on its key.
///
/// The system keyboard uses another cut of Apple's font, which apps cannot ask for: its round letters are narrower
/// and its signs larger. These are the sizes at which the font apps have comes closest, measured key by key.
private struct LabelLook {
    var size: CGFloat = 24, weight = UIFont.Weight(rawValue: 0.05), width = UIFont.Width.standard
    /// How far above the middle of the key it is.
    var lift: CGFloat = 1

    /// Between regular and medium, and one step narrower and wider than standard.
    private static let heavier = UIFont.Weight(rawValue: 0.115), narrow = UIFont.Width(rawValue: -0.1), wide = UIFont.Width(rawValue: 0.1)

    private static let signs: [String: LabelLook] = {
        var looks: [String: LabelLook] = [:]
        func set(_ labels: String, _ look: LabelLook) { for label in labels { looks[String(label)] = look } }
        set("OQCG", LabelLook(weight: heavier, width: narrow))
        set(".,", LabelLook(size: 31, weight: heavier, lift: -0.3))
        set("?!'", LabelLook(size: 28.5, weight: heavier, lift: 1.3))
        set("-()[]{}", LabelLook(size: 24.5, weight: heavier, lift: 3))
        set("_", LabelLook(weight: heavier, lift: -2.3))
        set("/\\", LabelLook(size: 21.3, weight: heavier, width: wide, lift: 3))
        set("|", LabelLook(size: 21.5, weight: heavier, lift: 3))
        set(":", LabelLook(size: 27.3, weight: heavier, lift: 1.2))
        set(";", LabelLook(weight: heavier))
        set("\"", LabelLook(weight: heavier))
        set("@", LabelLook(lift: 1.7))
        set("#", LabelLook(size: 27.5, lift: 1.5))
        set("%", LabelLook(size: 25, weight: heavier, width: narrow))
        set("^", LabelLook(size: 25, width: .condensed, lift: 0.3))
        set("*", LabelLook(size: 35.5, weight: .regular, lift: -5.7))
        set("+", LabelLook(size: 25, weight: .regular, lift: 2.8))
        set("=", LabelLook(size: 20.5, weight: heavier, lift: 2.5))
        set("<>", LabelLook(size: 30.5, width: .condensed, lift: 3.3))
        set("~", LabelLook(size: 26.5, weight: heavier, lift: 2.6))
        set("€£¥", LabelLook(size: 25.5, width: narrow))
        set("•", LabelLook(size: 39, lift: 3.8))
        return looks
    }()

    /// The keys that a field adds have sizes of their own, and other ones for each way of holding the phone:
    /// the size and the lift, in the order of `LabelFit.Way`.
    private static let added: [String: (weight: UIFont.Weight, width: UIFont.Width, sizes: [(CGFloat, CGFloat)])] = [
        "field-.": (heavier, .standard, [(33, -0.8), (26, -0.6), (35.5, -0.2), (30.5, -0.7)]),
        "field-/": (heavier, UIFont.Width(rawValue: 0.2), [(29, 4.4), (23.8, 3.4), (32.6, 4.2), (29.4, 4.3)]),
        "field-.com": (.regular, .standard, [(21, 2.5), (21, 1.7), (22.4, 3.9), (22.4, 3.4)]),
        "field-@": (UIFont.Weight(rawValue: 0.05), .standard, [(23.4, 1.7), (21.7, 1.5), (25.4, 1.8), (25.7, 1.9)]),
        "field-#": (.semibold, wide, [(16, 0.6), (15, 0.9), (17, 1.2), (17.5, 0.9)]),
        // The full stop beside a space bar is a small one.
        "small .": (.regular, .standard, [(18.5, 1.8), (18.5, 1), (20.4, 2.9), (20, 2.2)]),
    ]

    /// How the label of a key that the field adds is set; its size and lift are final.
    static func added(_ key: KeyboardKey, _ way: LabelFit.Way) -> LabelLook? {
        guard let look = added[key.id == "field-." && key.offersEndings ? "small ." : key.id] else { return nil }
        let (size, lift) = look.sizes[way.rawValue]
        return LabelLook(size: size, weight: look.weight, width: look.width, lift: lift)
    }

    static func of(_ label: String) -> LabelLook {
        if let look = signs[label] { return look }
        let isSmallLetter = label.lowercased() == label && label.uppercased() != label
        return isSmallLetter ? LabelLook(size: 27.2, weight: .regular, lift: 3) : LabelLook()
    }
}

/// One key. It is as large as its cell, the key and half of the gaps around it, which is where it takes
/// touches and where assistive technology and tests find it; the key drawn in it is its `face`.
/// Touches go to `KeysView`.
private final class KeyView: UIView {
    private let label = UILabel()
    private let icon = UIImageView()
    var activate: () -> Void = {}
    /// The key as drawn.
    let face = UIView()
    var fit = LabelFit() { didSet { if fit != oldValue, let shown { draw(shown); setNeedsLayout() } } }
    /// How far above the middle of the key its label is.
    private var lift: CGFloat = 0 { didSet { if lift != oldValue { setNeedsLayout() } } }
    private var shown: KeyFace?
    private var shownSymbol: String?
    private(set) var shownLabel = ""
    private var isAccent = false

    private var isPressed = false { didSet { if isPressed != oldValue { paint() } } }
    /// While the keys are a trackpad.
    var isBlank = false {
        didSet {
            guard isBlank != oldValue else { return }
            label.alpha = isBlank ? 0 : 1
            icon.alpha = isBlank ? 0 : 1
            paint()
        }
    }
    private var pressedAt: CFTimeInterval = 0

    func press() {
        pressedAt = CACurrentMediaTime()
        isPressed = true
    }

    func release(now: Bool) {
        let pressed = pressedAt
        let left = shortestPress - (CACurrentMediaTime() - pressed)
        guard !now, left > 0 else { isPressed = false; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + left) { [weak self] in
            // Unless it was pressed again meanwhile.
            if let self, self.pressedAt == pressed { self.isPressed = false }
        }
    }

    init(key: KeyboardKey) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        // As on the system keyboard, the corners are circular, and there is no shadow.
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
        // Not its frame, which means nothing for the one that is turned around.
        label.bounds = CGRect(x: 0, y: 0, width: max(0, face.bounds.width - 4), height: face.bounds.height + 24)
        label.center = CGPoint(x: face.bounds.midX + 0.3, y: face.bounds.midY - lift)
        // The icons are a little off the middle, as the system keyboard's are.
        switch shown?.key.action {
        case .shift: icon.frame = face.bounds.offsetBy(dx: -fit.icon.x, dy: fit.icon.y)
        case .delete: icon.frame = face.bounds.offsetBy(dx: fit.icon.x, dy: fit.icon.y)
        default: icon.frame = face.bounds.offsetBy(dx: 0, dy: fit.returnDrop)
        }
    }

    override func accessibilityActivate() -> Bool {
        activate()
        return true
    }

    func show(_ next: KeyFace) {
        guard next != shown else { return }
        draw(next)
    }

    private func draw(_ next: KeyFace) {
        shown = next
        let key = next.key, shift = next.shift ?? .off, returnKey = next.returnKey ?? .newline, returnIsEnabled = next.returnIsEnabled
        var text: String? = key.label
        var symbol: String?
        var name = key.label
        var value: String?
        var enabled = true
        isAccent = false
        switch key.action {
        case .character, .text:
            if let look = LabelLook.added(key, fit.way) {
                label.font = .systemFont(ofSize: look.size, weight: look.weight, width: look.width)
                lift = look.lift
            } else {
                let look = LabelLook.of(key.label), isDot = key.label == "." || key.label == ","
                label.font = .systemFont(ofSize: look.size * fit.scale * (isDot ? fit.dots : 1), weight: look.weight, width: look.width)
                lift = look.lift * fit.scale - fit.drop - (isDot ? fit.dotDrop : 0)
            }
            // Drawn curly whatever the field takes, also as on the system keyboard.
            if key.label == "\"" { text = "\u{201D}" } else if key.label == "'" { text = "\u{2019}" }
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
            // The system sets 123 larger beside the signs than in the bottom row.
            label.font = .systemFont(ofSize: layer == .symbols ? 12.6 : (key.width < 2 ? 14.5 : 13.3 * fit.layerScale), weight: .medium)
            lift = layer == .symbols ? 1 : 0.2
            name = layer == .letters ? "Letters" : (layer == .numbers ? "Numbers" : "Symbols")
        }
        // In the narrow cut of the font > is smaller than <, so it is drawn as that one turned around.
        let isTurned = text == ">"
        label.text = isTurned ? "<" : text
        label.transform = isTurned ? CGAffineTransform(scaleX: -1, y: 1) : .identity
        label.isHidden = text == nil
        icon.isHidden = symbol == nil
        if let symbol { setIcon(symbol) }
        shownLabel = text ?? ""
        accessibilityLabel = name
        accessibilityValue = value
        alpha = enabled ? 1 : 0.45
        if enabled { accessibilityTraits.remove(.notEnabled) } else { accessibilityTraits.insert(.notEnabled) }
        paint()
    }

    private func paint() {
        // Every key is the same white, as on the system keyboard since iOS 26. A pressed one changes as it does there:
        // a little under a letter that pops up, more on the other keys.
        let plain = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.155) : .white }
        let pressed = popsUp
            ? UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.315) : UIColor(white: 0.9, alpha: 1) }
            : UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.44) : UIColor(red: 197 / 255, green: 197 / 255, blue: 201 / 255, alpha: 1) }
        let blank = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.095) : UIColor(red: 242 / 255, green: 242 / 255, blue: 247 / 255, alpha: 1) }
        if isBlank {
            face.backgroundColor = blank
        } else if isAccent {
            face.backgroundColor = isPressed ? UIColor.systemBlue.withAlphaComponent(0.7) : .systemBlue
            label.textColor = .white
            icon.tintColor = .white
        } else {
            face.backgroundColor = isPressed ? pressed : plain
            label.textColor = .label
            icon.tintColor = .label
        }
        if case .delete = shown?.key.action { setIcon(isPressed ? "delete.left.fill" : "delete.left") }
    }

    private var popsUp: Bool {
        switch shown?.key.action {
        case .character, .text: true
        default: false
        }
    }

    private func setIcon(_ symbol: String) {
        guard symbol != shownSymbol else { return }
        shownSymbol = symbol
        icon.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular))
    }
}

/// The sizes of the system keyboard, measured on its screenshots on the iPhone Duo in each of the four ways of
/// holding it: closed (466 points wide upright, 678 sideways) and open (669 upright, 951 sideways).
/// Other widths scale from the nearest of these. docs/evidence/key-geometry has the measurements.
struct KeyMetrics {
    let isShort: Bool
    let side, gap, sideKey, punctuationInset, layerKey, bottomGap, returnKey: CGFloat
    let keyHeight, pitch, top, height: CGFloat
    /// How round the corners of a key are.
    let corner: CGFloat
    /// How high the letter pops up in its box, and how large it is there next to its size on the closed iPhone Duo.
    let popUpHeight, popUpLetter: CGFloat
    let labels: LabelFit

    init(width: CGFloat, isShort: Bool) {
        self.isShort = isShort
        if isShort, width < 760 {
            let k = width / 678
            (side, gap, sideKey, punctuationInset) = (80 * k, 7 * k, 61.33 * k, 17.33 * k)
            (layerKey, bottomGap, returnKey) = (45.5 * k, 7 * k, 71.67 * k)
            (keyHeight, pitch, top, height, corner) = (33.33, 42.25, 4, 168.33, 10)
            (popUpHeight, popUpLetter) = (61.2, 0.85)
            labels = LabelFit(way: .closedSideways, scale: 0.925, layerScale: 0.935, drop: 0.8, dots: 0.88, returnDrop: 1.2)
        } else if isShort {
            // Other iPhones held sideways, which have not been measured.
            let k = width / 951
            (side, gap, sideKey, punctuationInset) = (85 * k, 10.67 * k, 90.67 * k, 20 * k)
            (layerKey, bottomGap, returnKey) = (61.33 * k, 12.67 * k, 97.67 * k)
            (keyHeight, pitch, top, height, corner) = (32, 40, 3, 164, 10)
            (popUpHeight, popUpLetter) = (60, 0.85)
            labels = LabelFit(way: .closedSideways, scale: 0.925, layerScale: 0.935, drop: 0.8, dots: 0.88, returnDrop: 1.2)
        } else if width >= 760 {
            let k = width / 951
            (side, gap, sideKey, punctuationInset) = (84.83 * k, 10 * k, 92.67 * k, 26 * k)
            (layerKey, bottomGap, returnKey) = (64 * k, 10 * k, 101 * k)
            (keyHeight, pitch, top, height, corner) = (38.67, 51.83, 9, 207, 12)
            (popUpHeight, popUpLetter) = (70.6, 1.045)
            labels = LabelFit(way: .openSideways, scale: 1.137, layerScale: 1.07, drop: 0.3, dots: 0.84, returnDrop: 0.8)
        } else if width >= 560 {
            let k = width / 669
            (side, gap, sideKey, punctuationInset) = (17.83 * k, 9 * k, 74.33 * k, 22 * k)
            (layerKey, bottomGap, returnKey) = (51 * k, 9 * k, 81 * k)
            (keyHeight, pitch, top, height, corner) = (45.67, 59.8, 4, 232, 12)
            (popUpHeight, popUpLetter) = (68.4, 1)
            labels = LabelFit(way: .openUpright, scale: 1.1, layerScale: 1.03, drop: 0.4, dotDrop: 0.5, returnDrop: -0.7)
        } else {
            let k = width / 466
            (side, gap, sideKey, punctuationInset) = (6.5 * k, 6 * k, 53.83 * k, 15 * k)
            (layerKey, bottomGap, returnKey) = ((width - 2 * 6.5 * k - 9 * 6 * k) / 10, 6 * k, 63 * k)
            (keyHeight, pitch, top, height, corner) = (44.67, 56, 4, 224, 10)
            (popUpHeight, popUpLetter) = (68.4, 1)
            labels = LabelFit(icon: CGPoint(x: 0.5, y: 0.7))
        }
    }

    /// How far from the middle of the gap above it each row but the first begins to take touches. Measured on the
    /// system keyboard with lines of taps; about the same however the phone is held. The space bar reaches up
    /// to its letters: a thumb comes down on it from above.
    static let borderOffsets: [CGFloat] = [4.5, 0.5, -6]

    /// Where the second, third and last row begin to take touches.
    var borders: [CGFloat] {
        Self.borderOffsets.enumerated().map { index, offset in top + CGFloat(index + 1) * pitch - (pitch - keyHeight) / 2 + offset }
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
        if last.action == .returnKey {
            return bottom(row, in: width)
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

    /// The layer key, what the field has, return. The keys a field adds are where the system keyboard has them, and
    /// the first one or the space bar also takes the place of its globe and emoji keys. Where the system keyboard has
    /// its dictation key, return is narrower for posts, and the full stop wider for a search.
    private func bottom(_ row: [KeyboardKey], in width: CGFloat) -> [ClosedRange<CGFloat>] {
        let from = side + layerKey + bottomGap
        var spans = [(width - side - wide(row.last!, else: returnKey))...(width - side)]
        let inner = row.dropFirst().dropLast()
        // Three keys share what is right of the system's emoji key.
        let third = (spans[0].lowerBound - from - 2 * (layerKey + bottomGap) - 3 * bottomGap) / 3
        for key in inner.reversed().dropLast() {
            let to = spans[0].lowerBound - bottomGap
            spans.insert((to - wide(key, else: third))...to, at: 0)
        }
        spans.insert(from...(spans[0].lowerBound - bottomGap), at: 0)
        return [side...(side + layerKey)] + spans
    }

    private func wide(_ key: KeyboardKey, else other: CGFloat) -> CGFloat {
        key.width == 1 ? layerKey : (key.width == 2 ? 2 * layerKey + bottomGap : other)
    }

    private func isCharacter(_ key: KeyboardKey) -> Bool {
        if case .character = key.action { return true }
        return false
    }
}

/// The letter under the finger, shown above it.
private final class KeyBubble: UIView {
    private let label = UILabel()
    var height: CGFloat = 68.4, scale: CGFloat = 1
    /// Measured on the system keyboard.
    private static let widening = 24.0, gap = 2.7, letterSize = 40.0, otherSize = 38.0, wordSize = 17.0

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.405, alpha: 1) : .white }
        layer.cornerRadius = 14.5
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.08
        layer.shadowRadius = 14
        layer.shadowOffset = CGSize(width: 0, height: 3)
        isHidden = true
        label.textAlignment = .center
        label.textColor = .label
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not from a nib") }

    private var shownAt: CFTimeInterval = 0

    /// The finger lifted.
    func leave() {
        guard !isHidden else { return }
        let shown = shownAt
        let left = shortestPress - (CACurrentMediaTime() - shown)
        guard left > 0 else { isHidden = true; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + left) { [weak self] in
            // Unless it shows another letter by now.
            if let self, self.shownAt == shown { self.isHidden = true }
        }
    }

    /// `top` is as high as the keyboard may draw.
    func show(_ text: String, above key: CGRect, in bounds: CGRect, top: CGFloat) {
        let isSmallLetter = text.lowercased() == text && text.uppercased() != text
        // .com, the only one with more than a letter.
        let isWord = text.count > 1
        label.font = .systemFont(ofSize: (isWord ? Self.wordSize : isSmallLetter ? Self.letterSize : Self.otherSize) * scale, weight: .regular)
        label.text = text
        let size = CGSize(width: key.width + (isWord ? 2 : 1) * Self.widening, height: isWord ? height - 5.5 : height)
        let x = min(max(key.midX - size.width / 2, 0), bounds.width - size.width)
        // Above the first row there are a few points less than the system keyboard takes there.
        let bottom = key.minY - Self.gap, y = max(bottom - size.height, top)
        frame = CGRect(x: x, y: y, width: size.width, height: bottom - y)
        label.frame = CGRect(x: 0, y: bottom - y - size.height, width: size.width, height: size.height)
        // Told its outline, iOS need not work out the shadow from the pixels for every letter.
        layer.shadowPath = UIBezierPath(roundedRect: self.bounds, cornerRadius: layer.cornerRadius).cgPath
        shownAt = CACurrentMediaTime()
        isHidden = false
    }
}
