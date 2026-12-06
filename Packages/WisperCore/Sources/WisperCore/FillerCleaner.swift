import Foundation

/// Removes hesitation sounds and leaves the speaker's wording alone.
public enum FillerCleaner {
    private static let rules: [(pattern: String, replacement: String)] = [
        // English hesitations as whole words, with the comma that trails them.
        (#"(?i)\b(?:u+m+|u+h+|uhm+|erm+|hmm+)\b[,，]?\s*"#, ""),
        // 嗯 and 呃 are hesitations wherever they appear.
        (#"[嗯呃]+[，,、]?\s*"#, ""),
        // 啊 is a filler only when it stands alone as a clause; 好啊 keeps its particle.
        (#"(^|[，。！？,.!?\s])啊+[，,、]\s*"#, "$1"),
        (#"([，,、])\s*(?:[，,、]\s*)+"#, "$1"),
        (#"[ \t]{2,}"#, " "),
        (#"^[，,、。.\s]+"#, ""),
        (#"\s+$"#, ""),
    ]

    public static func clean(_ text: String) -> String {
        let cleaned = rules.reduce(text) { partial, rule in
            partial.replacingOccurrences(of: rule.pattern, with: rule.replacement, options: .regularExpression)
        }
        guard cleaned != text, let first = cleaned.first, first.isASCII, first.isLowercase else { return cleaned }
        return first.uppercased() + cleaned.dropFirst()
    }
}
