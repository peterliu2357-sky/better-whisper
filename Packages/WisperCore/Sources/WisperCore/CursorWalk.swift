import Foundation

/// The cursor while a finger on the held space bar moves it, as on the system keyboard: a point goes over the text with
/// the finger, and the cursor is in the gap between two characters that is nearest to it.
///
/// A keyboard is told little of the text, often only the sentence around the cursor, and not how the app draws it. So the
/// text is put together here from what the app tells along the way (`lacks`), and laid out as if in the usual size. Where
/// the app breaks a long line is only a guess: the cursor goes on over it, unlike over a real end.
public struct CursorWalk {
    public enum Side: Sendable { case before, after }

    private struct Line {
        /// The first character of it, and how far each gap is from its beginning.
        var start: Int
        var gaps: [Double]
        /// It ends with the paragraph or the text, not because it is full.
        var isLast: Bool
        var end: Double { gaps[gaps.count - 1] }

        func gap(nearestTo x: Double) -> Int {
            let right = gaps.firstIndex { $0 >= x } ?? gaps.count - 1
            return right > 0 && x - gaps[right - 1] < gaps[right] - x ? right - 1 : right
        }
    }

    public private(set) var text: [Character]
    /// Where the cursor is in it.
    public private(set) var cursor: Int
    /// Nothing comes before or after what is known.
    public var startIsKnown = false, endIsKnown = false

    private let lineWidth: Double, lineHeight: Double
    private let width: (Character) -> Double
    private var lines: [Line] = []
    /// The point that goes with the finger: from the beginning of a line, and from its middle.
    private var line = 0, x = 0.0, y = 0.0
    private var speed: Double?

    public init(before: String, after: String, lineWidth: Double, lineHeight: Double = 20.3, width: @escaping (Character) -> Double) {
        text = Array(before) + Array(after)
        cursor = before.count
        self.lineWidth = lineWidth
        self.lineHeight = lineHeight
        self.width = width
        layOut()
        putPoint(at: cursor, beside: 0)
    }

    /// How much further than the finger the cursor goes, for points per second. Measured on the system keyboard.
    static func gain(_ speed: Double) -> Double { 1 + 0.75 * min(max((speed - 80) / 240, 0), 1) }

    /// The finger went this far in this time.
    public mutating func slide(dx: Double, dy: Double, seconds: TimeInterval) {
        if seconds > 0 {
            // A finger that rested sends nothing meanwhile: then it moved only just now.
            let now = (dx * dx + dy * dy).squareRoot() / (seconds > 0.05 ? max(seconds - 0.05, 1 / 60) : seconds)
            speed = speed.map { $0 + (now - $0) * 0.5 } ?? now
        }
        let gain = Self.gain(speed ?? 0)
        x += dx * gain
        y += dy * gain
    }

    /// The side on which more of the text has to be known before the cursor can go to the point.
    public mutating func lacks() -> Side? {
        while true {
            if y < -lineHeight / 2 {
                // A line that does not begin where what is known begins is as good as known.
                if !startIsKnown, line <= 1 { return .before }
                guard line > 0 else { y = -lineHeight / 2; continue }
                line -= 1
                y += lineHeight
            } else if y > lineHeight / 2 {
                if !startIsKnown, line == 0 { return .before }
                if !endIsKnown, line >= lines.count - 2 { return .after }
                guard line < lines.count - 1 else { y = lineHeight / 2; continue }
                line += 1
                y -= lineHeight
            } else if x < 0 {
                if !startIsKnown, line == 0 { return .before }
                guard line > 0, !lines[line - 1].isLast else { x = 0; continue }
                line -= 1
                x += lines[line].end
            } else if x > lines[line].end {
                if !endIsKnown, line == lines.count - 1 { return .after }
                if !lines[line].isLast {
                    x -= lines[line].end
                    line += 1
                    continue
                }
                // Beside a short line the point stays where the finger has it, as far as a line can be long.
                x = min(x, lines.count == 1 ? lines[line].end : max(lines[line].end, lineWidth))
                return nil
            } else {
                return nil
            }
        }
    }

    /// Puts the cursor where the point is. Returns how far it goes, as UIKit counts: in UTF-16 units.
    public mutating func follow() -> Int { go(to: lines[line].start + lines[line].gap(nearestTo: x)) }

    /// To where the app tells what comes before or after.
    public mutating func goToStart() -> Int { go(to: 0) }
    public mutating func goToEnd() -> Int { go(to: text.count) }

    /// The cursor was moved by this many characters otherwise.
    public mutating func stepped(by characters: Int) { cursor = min(max(cursor + characters, 0), text.count) }

    private mutating func go(to place: Int) -> Int {
        let passed = text[min(cursor, place)..<max(cursor, place)].reduce(0) { $0 + $1.utf16.count }
        defer { cursor = place }
        return place < cursor ? -passed : passed
    }

    /// The app told more. The point stays beside the character it is at.
    public mutating func prepend(_ more: String) { add { $0.insert(contentsOf: Array(more), at: 0); return more.count } }
    public mutating func append(_ more: String) { add { $0 += Array(more); return 0 } }

    private mutating func add(_ change: (inout [Character]) -> Int) {
        let gap = lines[line].gap(nearestTo: x), beside = x - lines[line].gaps[gap], place = lines[line].start + gap
        let moved = change(&text)
        cursor += moved
        layOut()
        putPoint(at: place + moved, beside: beside)
    }

    private mutating func putPoint(at place: Int, beside: Double) {
        line = lines.lastIndex { $0.start <= place } ?? 0
        x = lines[line].gaps[min(place - lines[line].start, lines[line].gaps.count - 1)] + beside
    }

    private mutating func layOut() {
        lines = []
        var start = 0, gaps = [0.0], wordBegins: Int?
        for (index, character) in text.enumerated() {
            if character.isNewline {
                lines.append(Line(start: start, gaps: gaps, isLast: true))
                (start, gaps, wordBegins) = (index + 1, [0], nil)
                continue
            }
            let wide = width(character)
            if gaps[gaps.count - 1] + wide > lineWidth, !character.isWhitespace, gaps.count > 1 {
                // The word that does not fit goes to the next line, unless the line is nothing but this word.
                let next = wordBegins ?? index, kept = next - start
                let moved = gaps[kept...].map { $0 - gaps[kept] }
                lines.append(Line(start: start, gaps: Array(gaps[...kept]), isLast: false))
                (start, gaps, wordBegins) = (next, moved, nil)
            }
            gaps.append(gaps[gaps.count - 1] + wide)
            if character.isWhitespace { wordBegins = index + 1 }
        }
        lines.append(Line(start: start, gaps: gaps, isLast: true))
    }
}
