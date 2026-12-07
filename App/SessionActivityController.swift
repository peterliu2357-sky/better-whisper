import ActivityKit
import Foundation

/// Keeps the Live Activity in step with the dictation session: there while the session is on,
/// gone when it is off. It is how the user sees, from any app or the Lock Screen, that the
/// microphone session is running, when it ends, and how to stop it.
@MainActor
final class SessionActivityController {
    private var activity: Activity<SessionActivityAttributes>?
    private var shown: SessionActivityAttributes.ContentState?

    var isShown: Bool { activity != nil }

    init() {
        // A Live Activity can outlive the app that started it. A new launch starts with the session off.
        let leftovers = Activity<SessionActivityAttributes>.activities
        Task { for activity in leftovers { await activity.end(nil, dismissalPolicy: .immediate) } }
    }

    func sync(isOn: Bool, endsAt: Date?, isRecording: Bool) {
        guard isOn else {
            guard let activity else { return }
            self.activity = nil
            shown = nil
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
            return
        }
        let state = SessionActivityAttributes.ContentState(endsAt: endsAt, isRecording: isRecording)
        guard state != shown else { return }
        let content = ActivityContent(state: state, staleDate: endsAt)
        if let activity {
            shown = state
            Task { await activity.update(content) }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            // iOS only lets an app start a Live Activity while it is on screen. The session starts
            // there too; if this fails, the next change of the session tries again.
            activity = try? Activity.request(attributes: SessionActivityAttributes(), content: content)
            shown = activity == nil ? nil : state
        }
    }
}
