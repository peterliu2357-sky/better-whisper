import Foundation

/// One key as a finger typed it, for finding out why wrong letters come out. Only kept while the user has
/// "Record typing diagnostics" on. A delete is a key like any other: what it follows was taken back.
public struct KeyStroke: Equatable, Sendable {
    /// The key that was typed, and the one the fixed grid of cells has at that place. They differ where the
    /// likelier letter reached into its neighbour.
    public var key: String, grid: String
    /// Where the finger came down and lifted, in points from the middle of the typed key; right and down are positive.
    public var down: CGPoint, up: CGPoint
    /// Seconds from the finger before this one coming down to this one, and from down to lift.
    public var since: TimeInterval?, held: TimeInterval

    public init(key: String, grid: String, down: CGPoint, up: CGPoint, since: TimeInterval?, held: TimeInterval) {
        (self.key, self.grid, self.down, self.up, self.since, self.held) = (key, grid, down, up, since, held)
    }

    /// The columns are explained by `SharedStore.keyStrokesText`.
    var line: String {
        func place(_ point: CGPoint) -> String { String(format: "%+.1f,%+.1f", point.x, point.y) }
        let since = since.map { String(Int(($0 * 1000).rounded())) } ?? "-"
        return "\(key) \(grid == key ? "=" : grid) \(place(down)) \(place(up)) \(since) \(Int((held * 1000).rounded()))"
    }
}

extension SharedStore {
    /// About as many keys as two or three pages of text.
    public static let mostKeyStrokes = 4000

    /// The user's choice in the app. Off until they turn it on. Turning it off throws away what was recorded.
    public var recordsKeyStrokes: Bool {
        get { read(File.recordsKeyStrokes) ?? false }
        nonmutating set {
            write(newValue, File.recordsKeyStrokes)
            if !newValue { clearKeyStrokes() }
        }
    }

    /// Adds to the record, and drops the oldest keys beyond the limit. Writes nothing while the switch is off.
    public func add(_ strokes: [KeyStroke]) { add(strokes, meanwhile: {}) }

    /// `meanwhile` stands for what the app may do between the look at the switch and the writing.
    func add(_ strokes: [KeyStroke], meanwhile: () -> Void) {
        guard recordsKeyStrokes, !strokes.isEmpty else { return }
        let lines = (keyStrokeLines + strokes.map(\.line)).suffix(Self.mostKeyStrokes)
        meanwhile()
        try? Data((lines.joined(separator: "\n") + "\n").utf8).write(to: url(File.keyStrokes), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        // Turned off in that moment: its deleting came before this writing, so it is done again.
        if !recordsKeyStrokes { clearKeyStrokes() }
    }

    public func clearKeyStrokes() { try? FileManager.default.removeItem(at: url(File.keyStrokes)) }

    public var keyStrokeCount: Int { keyStrokeLines.count }

    private var keyStrokeLines: [String] {
        ((try? String(contentsOf: url(File.keyStrokes), encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
    }

    /// What "Share diagnostics log" hands over: the log, and the keys only while the user has them recorded.
    public var diagnosticsText: String {
        guard recordsKeyStrokes else { return logText }
        return logText + """

        TYPING (the keys that were typed, newest last)
        key, key of the fixed grid if another, finger down and up from the middle of the key in points, ms since the key before, ms held

        """ + keyStrokeLines.joined(separator: "\n") + "\n"
    }
}
