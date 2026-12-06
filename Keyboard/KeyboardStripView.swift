import SwiftUI
import WisperCore

/// One row: switch keyboard, preview, record.
struct KeyboardStripView: View {
    @ObservedObject var model: KeyboardModel
    let switchKeyboard: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: switchKeyboard) {
                Image(systemName: "keyboard")
                    .font(.system(size: 20))
                    .frame(width: 44, height: 44)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
            }
            .accessibilityLabel("Switch keyboard")

            Text(previewText)
                .font(.callout)
                .foregroundStyle(previewIsHint ? .secondary : .primary)
                .lineLimit(2)
                .truncationMode(.head)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: model.recordTapped) {
                Image(systemName: recordIcon)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 44)
                    .background(recordColor, in: RoundedRectangle(cornerRadius: 12))
            }
            .disabled(!model.hasFullAccess || model.pending != nil || model.status.phase == .transcribing)
            .accessibilityLabel(model.status.phase == .recording ? "Stop recording" : "Record")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .tint(.primary)
    }

    private var previewIsHint: Bool {
        model.status.phase != .recording || model.status.partialText.isEmpty
    }

    private var previewText: String {
        guard model.hasFullAccess else { return "Turn on Allow Full Access in Settings → Keyboards → BetterWisper" }
        if let notice = model.notice { return notice }
        if let pending = model.pending {
            return pending.command.kind == .start ? "Starting…" : "Stopping…"
        }
        if let message = model.status.errorMessage, model.status.phase == .idle { return message }
        guard model.isAppListening else {
            return model.isOpeningApp ? "Swipe back here once BetterWisper opens" : "Tap record to start. BetterWisper opens once."
        }
        switch model.status.phase {
        case .idle: return "Tap to dictate"
        case .recording: return model.status.partialText.isEmpty ? "Listening…" : model.status.partialText
        case .transcribing: return "Transcribing…"
        }
    }

    private var recordIcon: String {
        if model.pending != nil { return "ellipsis" }
        switch model.status.phase {
        case .recording where model.isAppListening: return "stop.fill"
        case .transcribing where model.isAppListening: return "ellipsis"
        default: return "mic.fill"
        }
    }

    private var recordColor: Color {
        model.isAppListening && model.status.phase == .recording ? .red : .accentColor
    }
}
