import ActivityKit
import SwiftUI
import WidgetKit

@main
struct BetterWisperLiveBundle: WidgetBundle {
    var body: some Widget {
        SessionLiveActivity()
    }
}

struct SessionLiveActivity: Widget {
    static let tint = Color(red: 0.49, green: 0.36, blue: 0.96)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            HStack(spacing: 12) {
                SessionMark(isRecording: context.state.isRecording)
                    .font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.isRecording ? "Recording" : "Dictation session on")
                        .font(.headline)
                    SessionEnd(endsAt: context.state.endsAt)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                StopButton()
            }
            .padding()
            .activityBackgroundTint(Color.black.opacity(0.75))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    SessionMark(isRecording: context.state.isRecording)
                        .font(.title2)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(context.state.isRecording ? "Recording" : "Dictation session on")
                            .font(.headline)
                        SessionEnd(endsAt: context.state.endsAt)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    StopButton()
                }
            } compactLeading: {
                SessionMark(isRecording: context.state.isRecording)
            } compactTrailing: {
                if let endsAt = context.state.endsAt, endsAt > .now {
                    Text(timerInterval: Date.now...endsAt, countsDown: true)
                        .monospacedDigit()
                        .frame(maxWidth: 48)
                        .foregroundStyle(Self.tint)
                } else {
                    Text("On").foregroundStyle(Self.tint)
                }
            } minimal: {
                SessionMark(isRecording: context.state.isRecording)
            }
            .keylineTint(Self.tint)
        }
    }
}

private struct SessionMark: View {
    let isRecording: Bool

    var body: some View {
        Image(systemName: isRecording ? "waveform" : "mic.fill")
            .foregroundStyle(isRecording ? Color.red : SessionLiveActivity.tint)
    }
}

private struct SessionEnd: View {
    let endsAt: Date?

    var body: some View {
        if let endsAt {
            Text("Turns off at \(endsAt.formatted(date: .omitted, time: .shortened))")
        } else {
            Text("Stays on until you turn it off")
        }
    }
}

private struct StopButton: View {
    var body: some View {
        Button(intent: StopDictationSessionIntent()) {
            Label("Turn off", systemImage: "power")
                .labelStyle(.iconOnly)
                .font(.headline)
        }
        .tint(SessionLiveActivity.tint)
        .accessibilityLabel("Turn off dictation session")
    }
}
