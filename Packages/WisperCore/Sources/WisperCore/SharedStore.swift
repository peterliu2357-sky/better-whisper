import Foundation

/// App Group storage. The app writes status, the keyboard writes commands.
///
/// Every value is its own file, written atomically and read from disk each time.
/// Shared `UserDefaults` are cached per process, so a reader woken by a Darwin
/// notification can still see the previous value.
public struct SharedStore: Sendable {
    private let directory: URL
    enum File {
        static let status = "status.json"
        static let command = "command.json"
        static let consumedResult = "consumed-result.json"
        static let keyboardReady = "keyboard-ready.json"
        static let spokenLanguages = "spoken-languages.json"
        static let keepAlive = "keep-alive.json"
        static let log = "events.log"
        static let heartbeat = "heartbeat.json"
        static let levels = "levels.json"
        static let activeKeyboard = "active-keyboard.json"
        static let keyboardExpanded = "keyboard-expanded.json"
        static let recordsKeyStrokes = "records-key-strokes.json"
        static let keyStrokes = "key-strokes.log"
        static let lab = "lab.json"
        static let labAttempt = "lab-attempt.json"
        static let labNote = "lab-note.json"
    }

    public init(directory: URL) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    public static var appGroup: SharedStore {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedConfig.appGroup) else {
            preconditionFailure("App Group \(SharedConfig.appGroup) is missing from the entitlements")
        }
        return SharedStore(directory: container.appendingPathComponent("Dictation", isDirectory: true))
    }

    public var status: DictationStatus {
        get { read(File.status) ?? DictationStatus() }
        nonmutating set { write(newValue, File.status) }
    }

    public var command: DictationCommand? {
        get { read(File.command) }
        nonmutating set { write(newValue, File.command) }
    }

    public var consumedResultID: UUID? {
        get { read(File.consumedResult) }
        nonmutating set { write(newValue, File.consumedResult) }
    }

    /// The keyboard can only write here once Full Access is on, so this doubles as setup detection.
    public var keyboardHasFullAccess: Bool {
        get { read(File.keyboardReady) ?? false }
        nonmutating set { write(newValue, File.keyboardReady) }
    }

    public var keepAlive: KeepAlive {
        get { read(File.keepAlive) ?? .oneHour }
        nonmutating set { write(newValue, File.keepAlive) }
    }

    /// Whether the keyboard shows its keys under the dictation bar. The user's choice: it holds in
    /// every app and across restarts of the keyboard until they change it.
    public var keyboardIsExpanded: Bool {
        get { read(File.keyboardExpanded) ?? false }
        nonmutating set { write(newValue, File.keyboardExpanded) }
    }

    /// Languages this user has dictated in, as Whisper names them ("zh", "en", "es").
    public var spokenLanguages: Set<String> {
        get { read(File.spokenLanguages) ?? [] }
        nonmutating set { write(newValue, File.spokenLanguages) }
    }

    /// Written from the app's audio thread while its microphone session runs. `nil` once the session is off.
    public var heartbeat: Date? {
        get { read(File.heartbeat) }
        nonmutating set { write(newValue, File.heartbeat) }
    }

    /// Written from the app's audio thread while it records.
    public var levels: AudioLevels {
        get { read(File.levels) ?? AudioLevels() }
        nonmutating set { write(newValue, File.levels) }
    }

    /// The keyboard that appeared last. iOS keeps one keyboard process per host app, and one left behind
    /// by an app the user has moved on from must not collect a result meant for the keyboard on screen.
    public var activeKeyboardID: UUID? {
        get { read(File.activeKeyboard) }
        nonmutating set { write(newValue, File.activeKeyboard) }
    }

    public func isAppListening(now: Date) -> Bool {
        Liveness.isListening(heartbeat: heartbeat, now: now)
    }

    /// Returns the next result the keyboard should insert, and marks it consumed.
    public func takeResult(now: Date) -> DictationResult? {
        guard let result = status.lastResult, result.id != consumedResultID else { return nil }
        consumedResultID = result.id
        return result.isInsertable(now: now) ? result : nil
    }

    func url(_ file: String) -> URL { directory.appendingPathComponent(file) }

    func read<T: Decodable>(_ file: String) -> T? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(file)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    func write<T: Encodable>(_ value: T?, _ file: String) {
        let url = directory.appendingPathComponent(file)
        guard let value, let data = try? JSONEncoder().encode(value) else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        try? data.write(to: url, options: .atomic)
    }
}

// MARK: - Recording in the keyboard (experiment)

extension SharedStore {
    /// How the keyboard records and transcribes by itself; empty when the app does it, as always.
    /// "record" only records. "sf:zh-CN" and "analyzer:zh-CN" use Apple's recognizers, "whisper:<variant>" a Whisper model.
    public var labMode: String {
        get { read(File.lab) ?? "" }
        nonmutating set { write(newValue, File.lab) }
    }

    /// The mode of a dictation the keyboard has begun by itself and not ended. Still there when a new
    /// keyboard starts, it says that iOS ended the last one in the middle.
    public var labAttempt: String? {
        get { read(File.labAttempt) }
        nonmutating set { write(newValue, File.labAttempt) }
    }

    /// Why the keyboard turned its own recording off, for the app to show.
    public var labNote: String {
        get { read(File.labNote) ?? "" }
        nonmutating set { write(newValue, File.labNote) }
    }

    /// Whether the keyboard, as it is set now, turns speech into text with nothing asked of the app.
    /// Then nobody needs a session: the app has no reason to stay ready.
    public var keyboardTranscribesByItself: Bool {
        let parts = labMode.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return false }
        switch parts[0] {
        case "sf", "analyzer": return true
        case "whisper": return FileManager.default.fileExists(atPath: labModels.appendingPathComponent(parts[1]).appendingPathComponent("AudioEncoder.mlmodelc").path)
        default: return false
        }
    }

    /// Where the app puts the models the keyboard may load.
    public var labModels: URL { directory.appendingPathComponent("LabModels", isDirectory: true) }

    /// The last recording the keyboard made, as 16 kHz mono floats, to compare transcribers on the same audio.
    public var labAudio: URL { directory.appendingPathComponent("lab-audio.f32") }
}

// MARK: - Event log

extension SharedStore {
    private static let maxLogBytes = 48_000

    /// One line per event from either process, so a failed dictation can be reconstructed.
    public func log(_ source: LogSource, _ message: String, now: Date = Date()) {
        let line = "\(Self.logTime.string(from: now)) \(source.rawValue) \(message)\n"
        let url = directory.appendingPathComponent(File.log)
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(line.utf8))
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }

    public var logText: String {
        (try? String(contentsOf: directory.appendingPathComponent(File.log), encoding: .utf8)) ?? ""
    }

    /// Keeps the newest half once the log passes its size limit. The app calls this at launch.
    public func trimLog() {
        let text = logText
        guard text.utf8.count > Self.maxLogBytes else { return }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        let kept = lines.suffix(lines.count / 2).joined(separator: "\n") + "\n"
        try? Data(kept.utf8).write(to: directory.appendingPathComponent(File.log), options: .atomic)
    }

    private static let logTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()
}

public enum LogSource: String, Sendable {
    case app = "APP"
    case keyboard = "KBD"
}

/// How long the dictation session stays on after it was last used.
public enum KeepAlive: String, CaseIterable, Codable, Sendable {
    case fifteenMinutes, oneHour, untilTurnedOff

    public var title: String {
        switch self {
        case .fifteenMinutes: return "15 min"
        case .oneHour: return "1 hour"
        case .untilTurnedOff: return "Until off"
        }
    }

    var minutes: Double? {
        switch self {
        case .fifteenMinutes: return 15
        case .oneHour: return 60
        case .untilTurnedOff: return nil
        }
    }

    /// When a session last used at `lastUse` turns itself off; nil when it never does.
    /// `minute` is the length of a minute in seconds, which tests shorten.
    public func sessionEnd(after lastUse: Date, minute: TimeInterval = 60) -> Date? {
        minutes.map { lastUse.addingTimeInterval($0 * minute) }
    }
}
