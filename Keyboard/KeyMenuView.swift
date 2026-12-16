import UIKit
import WisperCore

/// What a held key offers, above the key. Sizes as measured on the system keyboard.
final class KeyMenuView: UIView {
    private(set) var menu: KeyMenu?
    private(set) var chosen = KeyMenu.Place(row: 0, column: 0)
    private var items: [[UILabel]] = []
    private let mark = UIView()
    private static let inset: CGFloat = 10, between: CGFloat = 20, gap: CGFloat = 2.7

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.405, alpha: 1) : .white }
        layer.cornerRadius = 20
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.08
        layer.shadowRadius = 14
        layer.shadowOffset = CGSize(width: 0, height: 3)
        mark.layer.cornerRadius = 10
        mark.backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.3) : UIColor(white: 0.895, alpha: 1) }
        addSubview(mark)
        isHidden = true
        accessibilityIdentifier = "key-menu"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not from a nib") }

    var text: String? { menu.map { $0[chosen] } }
    var isOnFirst: Bool { chosen == menu?.first }

    /// `key` is the key as the system keyboard draws it. The first choice stands above it, as far as the menu stays
    /// between `left` and `right`.
    func show(_ menu: KeyMenu, above key: CGRect, isSmall: Bool, left: CGFloat, right: CGFloat, top: CGFloat) {
        self.menu = menu
        chosen = menu.first
        items.joined().forEach { $0.removeFromSuperview() }
        let isWords = menu.rows.joined().contains { $0.count > 1 }
        let longest = CGFloat(menu.rows.map(\.count).max() ?? 1)
        // Words need more room than a letter key has.
        let wanted = isWords && isSmall ? key.width * 1.414 : key.width + 4
        let wide = min(wanted, (right - left - 2 * Self.inset) / longest)
        let rows = CGFloat(menu.rows.count)
        let room = key.minY - Self.gap - top
        let high = min(isWords ? (key.height < 40 ? 39 : 43.2) : 50, (room - 2 * Self.inset - (rows - 1) * Self.between) / rows)
        items = menu.rows.map { row in
            row.map { text in
                let label = UILabel()
                label.text = text
                label.textAlignment = .center
                label.textColor = .label
                label.font = .systemFont(ofSize: isWords ? 17 : 22)
                label.adjustsFontSizeToFitWidth = true
                label.minimumScaleFactor = 0.6
                addSubview(label)
                return label
            }
        }
        let size = CGSize(width: longest * wide + 2 * Self.inset, height: rows * high + (rows - 1) * Self.between + 2 * Self.inset)
        let x = key.midX - Self.inset - (CGFloat(menu.first.column) + 0.5) * wide
        frame = CGRect(x: Self.place(x, width: size.width, item: wide, left: left, right: right), y: key.minY - Self.gap - size.height, width: size.width, height: size.height)
        for (index, row) in items.enumerated() {
            let left = Self.inset + (longest - CGFloat(row.count)) / 2 * wide
            for (column, label) in row.enumerated() {
                label.frame = CGRect(x: left + CGFloat(column) * wide, y: Self.inset + CGFloat(index) * (high + Self.between), width: wide, height: high)
                // A letter is drawn a little above the middle of its place. The places stay as they are.
                label.bounds.origin.y = isWords ? 0 : 0.8
            }
        }
        layer.shadowPath = UIBezierPath(roundedRect: self.bounds, cornerRadius: layer.cornerRadius).cgPath
        mark.frame = items[chosen.row][chosen.column].frame
        isHidden = false
    }

    /// Where a menu begins that would best begin at `x`. One that would stick out stops at the edge. But if it is so wide
    /// that less than an item is free beside it, it goes to the other edge, as on the system keyboard.
    static func place(_ x: CGFloat, width: CGFloat, item: CGFloat, left: CGFloat, right: CGFloat) -> CGFloat {
        let isFull = right - left - width < item
        if x < left { return isFull ? right - width : left }
        if x + width > right { return isFull ? left : right - width }
        return x
    }

    /// The finger is at `point` of the view this one is in. Until it leaves the key, the first choice stays.
    func follow(_ point: CGPoint, from key: CGRect) {
        guard let menu else { return }
        let here = CGPoint(x: point.x - frame.minX, y: point.y - frame.minY)
        // The nearest row; from the key itself that is the lowest.
        let row = items.indices.min { abs(items[$0][0].frame.midY - here.y) < abs(items[$1][0].frame.midY - here.y) } ?? menu.first.row
        let column = items[row].indices.min { abs(items[row][$0].frame.midX - here.x) < abs(items[row][$1].frame.midX - here.x) } ?? menu.first.column
        chosen = key.contains(point) ? menu.first : .init(row: row, column: column)
        mark.frame = items[chosen.row][chosen.column].frame
    }

    func hide() {
        menu = nil
        isHidden = true
    }
}
