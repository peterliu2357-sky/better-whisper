import Foundation

/// The cursor while a finger on the held space bar moves it, as on the system keyboard: a point goes over the text with
/// the finger, and the cursor is in the gap between two characters that is nearest to it.
///
/// A keyboard is told the text around the cursor, but not how the app draws it. So the lines are laid out here, as if in
/// the usual size. Where the app breaks a long line is only a guess: the cursor goes on over it, unlike over a real end.
public struct CursorWalk {
    private struct Line {
        /// The first character of it, and how far each gap is from its beginning.
        var start: Int
        var gaps: [Double]
        /// It ends with the paragraph or the text, not because it is full.
        var isLast: Bool
        var end: Double { gaps[gaps.count - 1] }
    }

    private let characters: [Character]
    private let lines: [Line]
    private let lineWidth: Double, lineHeight: Double
    private var line = 0
    private var gap = 0
    /// The point that goes with the finger: from the beginning of the line, and from its middle.
    private var x = 0.0, y = 0.0
    private var speed: Double?

    /// The last move wanted to leave what is known of the text.
    public private(set) var wantsToGoBack = false, wantsToGoOn = false

    public init(before: String, after: String, lineWidth: Double, lineHeight: Double = 20.3, width: (Character) -> Double) {
        characters = Array(before) + Array(after)
        self.lineWidth = lineWidth
        self.lineHeight = lineHeight
        var lines: [Line] = []
        var start = 0, gaps = [0.0], wordBegins: Int?
        for (index, character) in characters.enumerated() {
            if character.isNewline {
                lines.append(Line(start: start, gaps: gaps, isLast: true))
                (start, gaps, wordBegins) = (index + 1, [0], nil)
                continue
            }
            let end = gaps[gaps.count - 1] + width(character)
            if end > lineWidth, !character.isWhitespace, gaps.count > 1 {
                // The word that does not fit goes to the next line, unless the line is nothing but this word.
                let next = wordBegins ?? index, kept = next - start
                let moved = gaps[kept...].map { $0 - gaps[kept] }
                lines.append(Line(start: start, gaps: Array(gaps[...kept]), isLast: false))
                (start, gaps, wordBegins) = (next, Array(moved), nil)
                gaps.append(gaps[gaps.count - 1] + width(character))
            } else {
                gaps.append(end)
                if character.isWhitespace { wordBegins = index + 1 }
            }
        }
        lines.append(Line(start: start, gaps: gaps, isLast: true))
        self.lines = lines
        let cursor = before.count
        line = lines.lastIndex { $0.start <= cursor } ?? 0
        gap = min(cursor - lines[line].start, lines[line].gaps.count - 1)
        x = lines[line].gaps[gap]
    }

    /// How much further than the finger the cursor goes, for points per second. Measured on the system keyboard.
    static func gain(_ speed: Double) -> Double { 1 + 0.75 * min(max((speed - 80) / 270, 0), 1) }

    /// The finger went this far in this time. Returns how far the cursor goes, as UIKit counts: in UTF-16 units.
    public mutating func move(dx: Double, dy: Double, seconds: TimeInterval) -> Int {
        if seconds > 0 {
            let now = (dx * dx + dy * dy).squareRoot() / seconds
            speed = speed.map { $0 + (now - $0) * 0.4 } ?? now
        }
        let gain = Self.gain(speed ?? 0)
        let from = lines[line].start + gap
        x += dx * gain
        y += dy * gain
        wantsToGoBack = false
        wantsToGoOn = false

        while y < -lineHeight / 2, line > 0 { line -= 1; y += lineHeight }
        while y > lineHeight / 2, line < lines.count - 1 { line += 1; y -= lineHeight }
        // Beyond the first and the last line there is nothing to go to, and the way back begins at once.
        if y < -lineHeight / 2 { y = -lineHeight / 2; wantsToGoBack = true }
        if y > lineHeight / 2 { y = lineHeight / 2; wantsToGoOn = true }

        while x < 0, line > 0, !lines[line - 1].isLast { line -= 1; x += lines[line].end }
        while x > lines[line].end, !lines[line].isLast { x -= lines[line].end; line += 1 }
        if x < 0 {
            x = 0
            if line == 0 { wantsToGoBack = true }
        }
        // Beside a short line the point stays where the finger has it, as far as a line can be long.
        let end = lines[line].end
        if x > end, line == lines.count - 1, dx > 0 { wantsToGoOn = true }
        x = min(x, line == lines.count - 1 && lines.count == 1 ? end : max(end, lineWidth))

        let gaps = lines[line].gaps
        let right = gaps.firstIndex { $0 >= x } ?? gaps.count - 1
        gap = right > 0 && x - gaps[right - 1] < gaps[right] - x ? right - 1 : right
        let to = lines[line].start + gap
        let passed = characters[min(from, to)..<max(from, to)].reduce(0) { $0 + $1.utf16.count }
        return to < from ? -passed : passed
    }
}
