import SwiftUI
import WisperCore

/// The dictation bar: switch keyboard, show or hide the keys, preview, record.
struct KeyboardStripView: View {
    @ObservedObject var model: KeyboardModel
    let switchKeyboard: () -> Void

    /// What the middle of the strip tells the user. Each case looks different on purpose,
    /// so a failure shows where it happened: no sound, processing, or the app not answering.
    private enum Display: Equatable {
        case needsFullAccess
        case problem(String)
        case sending(String)
        case openingApp
        case ready(String)
        case listening(String)
        case transcribing
    }

    var body: some View {
        HStack(spacing: 10) {
            Button(action: switchKeyboard) {
                Image(systemName: "globe")
                    .font(.system(size: 20))
                    .frame(width: 40, height: 44)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
            }
            .accessibilityLabel("Switch keyboard")

            // Keys or no keys is the user's to choose; it stays as they left it, in every app.
            Button(action: model.toggleExpanded) {
                Image(systemName: model.isExpanded ? "keyboard.chevron.compact.down" : "keyboard")
                    .font(.system(size: 18))
                    .frame(width: 40, height: 44)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
            }
            .accessibilityIdentifier("expand-button")
            .accessibilityLabel(model.isExpanded ? "Hide keys" : "Show keys")
            .accessibilityValue(model.isExpanded ? "expanded" : "collapsed")

            preview
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("dictation-status")

            // With the keys shown, delete and return are among them.
            if !isListening, !model.isExpanded {
                // Not a Button: it has to know when the finger goes down and when it lifts, to repeat while held.
                Image(systemName: "delete.left")
                    .font(.system(size: 18))
                    .frame(width: 40, height: 40)
                    .background(.thinMaterial, in: Circle())
                    .contentShape(Circle())
                    .opacity(canDelete ? 1 : 0.4)
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { _ in if canDelete { model.deletePressed() } }
                        .onEnded { _ in model.deleteReleased() })
                    .accessibilityElement()
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("delete-button")
                    .accessibilityLabel("Delete")
                    .accessibilityAction { model.deletePressed(); model.deleteReleased() }

                Button(action: model.returnTapped) {
                    Image(systemName: model.returnKey.symbol)
                        .font(.system(size: 17, weight: .medium))
                        .frame(width: 40, height: 40)
                        .background(.thinMaterial, in: Circle())
                }
                .disabled(!canDelete || !model.returnIsEnabled)
                .accessibilityIdentifier("return-button")
                .accessibilityLabel(model.returnKey.label)
                .accessibilityValue(model.returnKey.rawValue)
            }

            if isListening {
                Button(action: model.cancelTapped) {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .background(.thinMaterial, in: Circle())
                }
                .accessibilityIdentifier("cancel-button")
                .accessibilityLabel("Cancel recording")
            }

            Button(action: model.recordTapped) {
                Group {
                    if isListening {
                        Color.clear
                    } else if display == .transcribing || isSending {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "mic.fill").font(.system(size: 22, weight: .semibold))
                    }
                }
                .foregroundStyle(.white)
                .frame(width: isListening ? 92 : 52, height: 44)
                .background(isListening ? Color.red : Color.accentColor, in: Capsule())
            }
            .disabled(!model.hasFullAccess || isSending || display == .transcribing)
            .accessibilityIdentifier("record-button")
            .accessibilityLabel(isListening ? "Stop recording" : "Record")
            .accessibilityValue(buttonState)
            .overlay {
                // The record button itself becomes the live waveform, so sound reaching the microphone is visible
                // where the user tapped. An overlay, so that it stays its own accessibility element.
                if isListening {
                    WaveformView(levels: model.levels, barCount: 12)
                        .foregroundStyle(.white)
                        .frame(width: 92, height: 44)
                        .allowsHitTesting(false)
                }
            }
        }
        .animation(.snappy(duration: 0.2), value: isListening)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .tint(.primary)
    }

    @ViewBuilder private var preview: some View {
        switch display {
        case .listening(let partial):
            Text(partial.isEmpty ? (modelIsLoading ? "Listening… The speech model is still loading, keep talking." : "Listening…") : partial)
                .font(.callout)
                .foregroundStyle(partial.isEmpty ? .secondary : .primary)
                .lineLimit(2)
                .truncationMode(.head)
        case .transcribing:
            // Shown from the instant stop is tapped, with a running clock, so a slow model never looks like a dead one.
            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                HStack(spacing: 8) {
                    ProgressView()
                    Text("\(modelIsLoading ? "Loading speech model…" : "Transcribing…") \(elapsed(at: context.date))")
                        .font(.callout)
                        .monospacedDigit()
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("transcribing-indicator")
        case .problem(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(.orange)
                .lineLimit(2)
        case .needsFullAccess:
            hint("Turn on Allow Full Access in Settings → General → Keyboard → Keyboards → BetterWisper")
        case .ready(let text):
            hint(text)
        case .sending(let text):
            hint(text)
        case .openingApp:
            hint("Swipe back here once BetterWisper opens")
        }
    }

    private func elapsed(at date: Date) -> String {
        guard let start = model.stoppedAt else { return "" }
        return "\(max(0, Int(date.timeIntervalSince(start)))) s"
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary).lineLimit(2)
    }

    /// The button's three states, by name, for assistive technology and the end-to-end tests.
    private var buttonState: String {
        if isListening { return "recording" }
        return display == .transcribing || isSending ? "processing" : "idle"
    }

    private var modelIsLoading: Bool { model.status.modelIsLoading == true }

    /// Deleting while the model is working would race with the text about to arrive.
    private var canDelete: Bool {
        model.hasFullAccess && !isSending && display != .transcribing
    }

    private var isListening: Bool {
        if case .listening = display { return true }
        return false
    }

    private var isSending: Bool {
        if case .sending = display { return true }
        return false
    }

    private var display: Display {
        guard model.hasFullAccess else { return .needsFullAccess }
        if let notice = model.notice { return .problem(notice) }
        if let pending = model.pending {
            switch pending.command.kind {
            case .start: return .sending("Starting…")
            case .stop: return .transcribing
            case .cancel: return .sending("Cancelling…")
            }
        }
        if model.isOpeningApp { return .openingApp }
        guard model.isAppListening else { return .ready("Tap to dictate. BetterWisper opens the first time.") }
        switch model.status.phase {
        case .recording: return .listening(model.status.partialText)
        case .transcribing: return .transcribing
        case .idle:
            if let message = model.status.errorMessage { return .problem(message) }
            return .ready(modelIsLoading ? "Tap to dictate. The speech model is still loading." : "Tap to dictate")
        }
    }
}
