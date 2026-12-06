import Foundation

/// The app owns the microphone. The keyboard sends commands and renders status.
/// Both sides exchange these values through the App Group.
public enum SharedConfig {
    public static let appGroup = "group.com.peterliu.wisper"
    public static let recordURL = URL(string: "betterwisper://record")!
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

    public init(id: UUID = UUID(), text: String, createdAt: Date) {
        self.id = id
        self.text = text
        self.createdAt = createdAt
    }
}

public struct DictationStatus: Codable, Equatable, Sendable {
    public var phase: DictationPhase
    public var partialText: String
    public var lastResult: DictationResult?
    public var errorMessage: String?
    /// The app refreshes this while its recording session is warm.
    public var heartbeat: Date

    public init(
        phase: DictationPhase = .idle,
        partialText: String = "",
        lastResult: DictationResult? = nil,
        errorMessage: String? = nil,
        heartbeat: Date = .distantPast
    ) {
        self.phase = phase
        self.partialText = partialText
        self.lastResult = lastResult
        self.errorMessage = errorMessage
        self.heartbeat = heartbeat
    }

    public static let heartbeatInterval: TimeInterval = 1
    static let heartbeatTolerance: TimeInterval = 3

    /// False once the app has been suspended or has put its session to sleep.
    public func isAppListening(now: Date) -> Bool {
        now.timeIntervalSince(heartbeat) < Self.heartbeatTolerance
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

public enum RecordTapAction: Equatable, Sendable {
    case openApp
    case send(DictationCommand.Kind)
    case wait
}

public func recordTapAction(status: DictationStatus, now: Date) -> RecordTapAction {
    guard status.isAppListening(now: now) else { return .openApp }
    switch status.phase {
    case .idle: return .send(.start)
    case .recording: return .send(.stop)
    case .transcribing: return .wait
    }
}

extension DictationResult {
    static let maxInsertAge: TimeInterval = 120

    /// A result nobody collected for minutes would land in the wrong text field.
    public func isInsertable(now: Date) -> Bool {
        !text.isEmpty && now.timeIntervalSince(createdAt) < Self.maxInsertAge
    }
}
