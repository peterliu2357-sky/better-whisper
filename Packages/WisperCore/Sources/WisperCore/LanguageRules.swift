import Foundation

/// Which language a dictation is in is found out, not asked. These rules decide how.
///
/// Whisper writes Chinese with English words in it well only when it is shown an example (the prompt):
/// without it the English words lose their spaces and the characters can come out Traditional.
/// The same prompt ruins Spanish, French or German, which come out as Chinese nonsense.
/// So a dictation is transcribed either with the prompt (Chinese, English, or both mixed) or plainly
/// (every other language), and what the user speaks decides which of the two is tried first.
public enum LanguageRules {
    public enum Pass: Equatable, Sendable {
        /// For Chinese, English, or both in one sentence.
        case chineseAndEnglish
        /// For any language, as Whisper hears it.
        case plain
    }

    /// Below this, Whisper's guess at the language is often wrong: a single 对 is heard as Vietnamese.
    public static let trustedSeconds: TimeInterval = 2

    /// Chinese speakers get the pass that is right for them first, so they wait for one pass only.
    public static func firstPass(known: Set<String>) -> Pass {
        known.contains("zh") ? .chineseAndEnglish : .plain
    }

    /// The language Whisper heard is believed when the dictation is long enough, or when it is a
    /// language this user is known to speak.
    public static func isTrusted(detected: String, seconds: TimeInterval, known: Set<String>) -> Bool {
        seconds >= trustedSeconds || known.contains(detected)
    }

    /// The pass to run again with, when the first pass was the wrong one for the language heard.
    public static func secondPass(after first: Pass, detected: String, seconds: TimeInterval, known: Set<String>) -> Pass? {
        guard isTrusted(detected: detected, seconds: seconds, known: known) else { return nil }
        switch first {
        case .chineseAndEnglish: return ["zh", "en"].contains(detected) ? nil : .plain
        case .plain: return detected == "zh" ? .chineseAndEnglish : nil
        }
    }

    /// "zh-Hans-CN" and "en-US" as the system lists them, to "zh" and "en" as Whisper names them.
    public static func codes(fromPreferredLanguages identifiers: [String]) -> Set<String> {
        Set(identifiers.compactMap { $0.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map { String($0).lowercased() } })
    }
}
