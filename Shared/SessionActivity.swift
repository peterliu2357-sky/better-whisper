import ActivityKit
import AppIntents
import Foundation

/// The dictation session as iOS shows it on the Lock Screen and in the Dynamic Island.
/// Shared by the app, which starts and ends it, and the extension, which draws it.
struct SessionActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// When the session turns itself off; `nil` when it stays on until it is turned off.
        var endsAt: Date?
        var isRecording: Bool

        /// The time left to count down, as seen at `now`; `nil` once the end has come or when there is none.
        /// The clock is read once by the caller: a range built from a second reading could end before it starts.
        func countdown(from now: Date) -> ClosedRange<Date>? {
            guard let endsAt, endsAt > now else { return nil }
            return now...endsAt
        }
    }
}

/// The Stop button of the Live Activity. iOS runs it in the app, not in the extension.
struct StopDictationSessionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Turn off dictation session"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        SessionStopper.stop?()
        // Should the app have been restarted for this, there is no session left, only its Live Activity.
        for activity in Activity<SessionActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        return .result()
    }
}

/// Set by the app. In the extension it stays empty: the intent never runs there.
@MainActor
enum SessionStopper {
    static var stop: (() -> Void)?
}
