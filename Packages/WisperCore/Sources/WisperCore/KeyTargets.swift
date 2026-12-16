import Foundation

/// Which key a finger means when it lands near the border between two: the likelier letter reaches a little into
/// its neighbours, as on the system keyboard. How far was measured there (docs/evidence/key-geometry).
public struct KeyTargets: Sendable {
    /// A letter or the space bar, where it is touched and where it is drawn.
    public struct Key: Sendable {
        /// 0 to 25 for a to z, 26 for space.
        public let symbol: Int
        public let cell: CGRect
        public let face: CGRect

        public init?(_ action: KeyAction, cell: CGRect, face: CGRect) {
            switch action {
            case .space: symbol = 26
            case .character(let letter):
                guard let code = letter.utf8.first, letter.utf8.count == 1, (97...122).contains(code) else { return nil }
                symbol = Int(code) - 97
            default: return nil
            }
            self.cell = cell
            self.face = face
        }
    }

    /// The furthest a border moves, sideways and up or down, whatever the letters.
    public static let reach = CGSize(width: 7.5, height: 12)
    /// This close to the middle of a key, a tap types that key and nothing else.
    public static let certain: CGFloat = 15
    /// Points a border moves for each factor of e between two letters.
    private static let slope = CGSize(width: 2.5, height: 4)
    /// The border of the space bar already lies close under the letters. It moves up no more than this...
    private static let spaceReach: CGFloat = 3
    /// ...and down only to the middle of the gap: a space that comes out as a letter is worse than the other way round.
    private static let reachIntoSpace: CGFloat = 6

    private let odds: LetterOdds
    private var known: (word: String, logarithms: [Float])?

    public init(odds: LetterOdds = LetterOdds()) { self.odds = odds }

    /// The key meant by a touch at `point` that is in the cell of `key`, after the letters of `word`.
    public mutating func key(at point: CGPoint, in key: Key, among keys: [Key], after word: String) -> Key {
        guard !Self.isCertain(point, key) else { return key }
        if known?.word != word { known = (word, odds.logarithms(after: word)) }
        guard let likely = known?.logarithms else { return key }
        var best = key, bestMargin: CGFloat = 0
        for other in keys where other.symbol != key.symbol {
            // Nobody is about to end a word that has not begun, but a second space may still be meant.
            if word.isEmpty, other.symbol == 26 || key.symbol == 26 { continue }
            let across = max(other.cell.minX - point.x, point.x - other.cell.maxX, 0)
            let down = max(other.cell.minY - point.y, point.y - other.cell.maxY, 0)
            guard across < Self.reach.width, down < Self.reach.height else { continue }
            let gain = CGFloat(likely[other.symbol] - likely[key.symbol])
            guard gain > 0 else { continue }
            let width = min(gain * Self.slope.width, Self.reach.width)
            let furthest = other.symbol == 26 ? Self.spaceReach : (key.symbol == 26 ? Self.reachIntoSpace : Self.reach.height)
            let height = min(gain * Self.slope.height, furthest)
            // Near a corner both count, so that the reach is round and not a box.
            let margin = 1 - hypot(across / width, down / height)
            if margin > bestMargin { (best, bestMargin) = (other, margin) }
        }
        return best
    }

    private static func isCertain(_ point: CGPoint, _ key: Key) -> Bool {
        // The middle of a wide key, the space bar, is a line and not a point.
        let half = max(0, (key.face.width - key.face.height) / 2)
        let across = max(0, abs(point.x - key.face.midX) - (key.symbol == 26 ? half : 0))
        return hypot(across, point.y - key.face.midY) <= certain
    }
}
