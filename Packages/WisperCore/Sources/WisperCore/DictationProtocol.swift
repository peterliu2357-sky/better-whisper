import Foundation

/// The app owns the microphone. The keyboard sends commands and renders status.
/// Both sides exchange these values through the App Group.
public enum SharedConfig {
    public static let appGroup = "group.com.peterliu.wisper"
    public static let recordURL = URL(string: "betterwisper://record")!
    /// Turns the session on without recording: what the shortcut and a Shortcuts "Open URL" action use.
    public static let sessionOnURL = URL(string: "betterwisper://session-on")!
    public static let commandNotification = "com.peterliu.wisper.command"
    public static let statusNotification = "com.peterliu.wisper.status"
}

public enum DictationPhase: String, Codable, Sendable {
    case idle, recording, transcribing
}

public struct DictationResult: Codable, Equatable, Sendable {
    public let id: UUID
    public let text: String
    public let createdAt: Date
    /// False for a dictation made in the app's own Try it: it stays in the app, no keyboard types it.
    public let isForKeyboard: Bool

    public init(id: UUID = UUID(), text: String, createdAt: Date, isForKeyboard: Bool = true) {
        self.id = id
        self.text = text
        self.createdAt = createdAt
        self.isForKeyboard = isForKeyboard
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        text = try values.decode(String.self, forKey: .text)
        createdAt = try values.decode(Date.self, forKey: .createdAt)
        // A result written before this field existed was for the keyboard.
        isForKeyboard = try values.decodeIfPresent(Bool.self, forKey: .isForKeyboard) ?? true
    }
}

public struct DictationStatus: Codable, Equatable, Sendable {
    public var phase: DictationPhase
    public var partialText: String
    public var lastResult: DictationResult?
    public var errorMessage: String?
    /// The newest command the app has received. The keyboard waits for its own command to show up here.
    public var acknowledgedCommandID: UUID?
    /// True while the app is still loading the speech model. Recording works meanwhile; the text waits for it.
    public var modelIsLoading: Bool?

    public init(
        phase: DictationPhase = .idle,
        partialText: String = "",
        lastResult: DictationResult? = nil,
        errorMessage: String? = nil,
        acknowledgedCommandID: UUID? = nil,
        modelIsLoading: Bool? = nil
    ) {
        self.phase = phase
        self.partialText = partialText
        self.lastResult = lastResult
        self.errorMessage = errorMessage
        self.acknowledgedCommandID = acknowledgedCommandID
        self.modelIsLoading = modelIsLoading
    }
}

/// Whether the app's microphone session is running, judged by a timestamp the app
/// writes from its audio thread. iOS throttles a background app's main thread, so
/// the timestamp can be seconds old while the app is healthy.
public enum Liveness {
    public static let writeInterval: TimeInterval = 0.5
    static let tolerance: TimeInterval = 6

    public static func isListening(heartbeat: Date?, now: Date) -> Bool {
        guard let heartbeat else { return false }
        return now.timeIntervalSince(heartbeat) < tolerance
    }
}

public struct DictationCommand: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case start, stop, cancel }

    public let id: UUID
    public let kind: Kind
    public let issuedAt: Date

    public init(id: UUID = UUID(), kind: Kind, issuedAt: Date) {
        self.id = id
        self.kind = kind
        self.issuedAt = issuedAt
    }

    static let maxAge: TimeInterval = 5

    /// A command left behind while the app was suspended must not fire later.
    public func isFresh(now: Date) -> Bool {
        now.timeIntervalSince(issuedAt) < Self.maxAge
    }
}

/// Recent microphone loudness, oldest first, each 0 (silence) to 1 (loud). Drives the waveform.
public struct AudioLevels: Codable, Equatable, Sendable {
    public static let capacity = 28

    public var bars: [Float]
    public var updatedAt: Date
    /// How many bars this recording has produced so far. Lets a view scroll by exactly the bars
    /// that arrived, however irregularly it gets to look.
    public var total: Int

    public init(bars: [Float] = [], updatedAt: Date = .distantPast, total: Int = 0) {
        self.bars = bars
        self.updatedAt = updatedAt
        self.total = total
    }

    public mutating func append(rms: Float, now: Date) {
        total += 1
        bars.append(Self.bar(forRMS: rms))
        if bars.count > Self.capacity { bars.removeFirst(bars.count - Self.capacity) }
        updatedAt = now
    }

    /// Maps loudness to bar height on a decibel scale: quiet speech is around -40 dB, loud speech around -10 dB.
    public static func bar(forRMS rms: Float) -> Float {
        guard rms > 0 else { return 0 }
        let decibels = 20 * log10(rms)
        return min(1, max(0, (decibels + 55) / 45))
    }

    /// The loudest recent bar, for telling "the microphone hears something" from silence.
    public var peak: Float { bars.max() ?? 0 }

    /// Levels older than this belong to a recording that has ended.
    public func isLive(now: Date) -> Bool { now.timeIntervalSince(updatedAt) < 1 }
}

/// What a tap on the record button asks the app to do. `nil` while a transcription is running.
///
/// The keyboard always asks first and opens the app only when nothing answers:
/// a stale liveness reading must never by itself throw the user out of their app.
public func recordTapCommand(phase: DictationPhase, appIsListening: Bool) -> DictationCommand.Kind? {
    guard appIsListening else { return .start }
    switch phase {
    case .idle: return .start
    case .recording: return .stop
    case .transcribing: return nil
    }
}

/// A command the keyboard has sent and the app has not yet acknowledged.
public struct PendingCommand: Equatable, Sendable {
    public let command: DictationCommand
    /// How many times the keyboard has signalled the app about it.
    public var posts: Int

    /// Whether the app's microphone session looked alive when the command was sent.
    public let appWasListening: Bool

    public init(command: DictationCommand, posts: Int = 1, appWasListening: Bool = false) {
        self.command = command
        self.posts = posts
        self.appWasListening = appWasListening
    }

    public enum Step: Equatable, Sendable {
        case acknowledged
        case wait
        /// Signal the app again: a Darwin notification can be dropped.
        case repost
        /// The app is not running. The next tap has to open it.
        case giveUp
    }

    static let repostInterval: TimeInterval = 0.35

    /// A start that nobody answers means the app is not running, and opening it is the
    /// remedy, so that wait is short. But an app that was listening a moment ago is far more
    /// likely slow than gone, and throwing the user out of their app for a stall is worse than
    /// a few seconds of waiting. A stop has no remedy, so it keeps trying longer.
    var giveUpAfter: TimeInterval {
        guard command.kind == .start else { return 4 }
        return appWasListening ? 4.5 : 1.2
    }

    public func step(status: DictationStatus, now: Date) -> Step {
        if status.acknowledgedCommandID == command.id { return .acknowledged }
        let waited = now.timeIntervalSince(command.issuedAt)
        if waited >= giveUpAfter { return .giveUp }
        return waited >= Double(posts) * Self.repostInterval ? .repost : .wait
    }
}

extension DictationResult {
    static let maxInsertAge: TimeInterval = 120

    /// A result nobody collected for minutes would land in the wrong text field.
    public func isInsertable(now: Date) -> Bool {
        isForKeyboard && !text.isEmpty && now.timeIntervalSince(createdAt) < Self.maxInsertAge
    }
}

/// How many characters a held delete key removes at once: the word before the cursor with the
/// spaces after it. Chinese has no spaces between words, so a run without spaces counts a few characters.
public func wordLength(before text: String) -> Int {
    var count = 0
    var inWord = false
    for character in text.reversed() {
        if character.isWhitespace || character.isNewline {
            if inWord { break }
        } else {
            let isLatin = character.isASCII && (character.isLetter || character.isNumber)
            if inWord, !isLatin { break }
            inWord = true
            if !isLatin { count += 1; break }
        }
        count += 1
    }
    return max(1, count)
}
