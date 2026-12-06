import Foundation

/// App Group storage. The app writes status, the keyboard writes commands.
public struct SharedStore {
    private let defaults: UserDefaults
    private enum Key {
        static let status = "dictation.status"
        static let command = "dictation.command"
        static let consumedResult = "dictation.consumedResultID"
        static let keyboardReady = "keyboard.hasFullAccess"
        static let languageMode = "settings.languageMode"
    }

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public static var appGroup: SharedStore {
        guard let defaults = UserDefaults(suiteName: SharedConfig.appGroup) else {
            preconditionFailure("App Group \(SharedConfig.appGroup) is missing from the entitlements")
        }
        return SharedStore(defaults: defaults)
    }

    public var status: DictationStatus {
        get { decode(Key.status) ?? DictationStatus() }
        nonmutating set { encode(newValue, Key.status) }
    }

    public var command: DictationCommand? {
        get { decode(Key.command) }
        nonmutating set { encode(newValue, Key.command) }
    }

    public var consumedResultID: UUID? {
        get { defaults.string(forKey: Key.consumedResult).flatMap(UUID.init) }
        nonmutating set { defaults.set(newValue?.uuidString, forKey: Key.consumedResult) }
    }

    /// The keyboard can only write here once Full Access is on, so this doubles as setup detection.
    public var keyboardHasFullAccess: Bool {
        get { defaults.bool(forKey: Key.keyboardReady) }
        nonmutating set { defaults.set(newValue, forKey: Key.keyboardReady) }
    }

    public var languageMode: LanguageMode {
        get { defaults.string(forKey: Key.languageMode).flatMap(LanguageMode.init) ?? .mixedChineseEnglish }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Key.languageMode) }
    }

    /// Returns the next result the keyboard should insert, and marks it consumed.
    public func takeResult(now: Date) -> DictationResult? {
        guard let result = status.lastResult, result.id != consumedResultID else { return nil }
        consumedResultID = result.id
        return result.isInsertable(now: now) ? result : nil
    }

    private func decode<T: Decodable>(_ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func encode<T: Encodable>(_ value: T?, _ key: String) {
        defaults.set(value.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }
}

public enum LanguageMode: String, CaseIterable, Sendable {
    case mixedChineseEnglish, automatic, english

    public var title: String {
        switch self {
        case .mixedChineseEnglish: return "中文 + English"
        case .automatic: return "Auto detect"
        case .english: return "English only"
        }
    }
}
