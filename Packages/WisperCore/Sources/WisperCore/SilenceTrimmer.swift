import Foundation

/// Cuts the quiet before and after speech. Whisper invents words for long silence,
/// so a pause before tapping stop must not reach the model.
public enum SilenceTrimmer {
    /// Kept on each side of the speech, so soft word endings survive.
    static let padding: TimeInterval = 0.4
    static let frame: TimeInterval = 0.02

    public static func trim(_ samples: [Float], sampleRate: Double) -> [Float] {
        let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
        // Anything well below the loudest moment counts as quiet; the floor covers a silent recording.
        let threshold = max(0.003, peak * 0.04)
        let frameLength = max(1, Int(sampleRate * frame))
        func isLoud(_ start: Int) -> Bool {
            samples[start..<min(start + frameLength, samples.count)].contains { abs($0) >= threshold }
        }
        let starts = Array(stride(from: 0, to: samples.count, by: frameLength))
        guard let first = starts.first(where: isLoud), let last = starts.last(where: isLoud) else { return samples }
        let pad = Int(sampleRate * padding)
        let lower = max(0, first - pad)
        let upper = min(samples.count, last + frameLength + pad)
        return Array(samples[lower..<upper])
    }
}
