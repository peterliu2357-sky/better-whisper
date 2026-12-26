import SwiftUI
import UIKit
import WisperCore

struct HomeView: View {
    @EnvironmentObject private var engine: DictationEngine
    @EnvironmentObject private var router: HomeRouter
    @State private var copiedText: String?
    // Read so that the page is laid out again, with fonts of the new size, when the user changes the text size.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase

    /// From this width on there are two columns: the unfolded iPhone Duo.
    private static let wideWidth: CGFloat = 600

    var body: some View {
        NavigationStack(path: $router.path) {
            GeometryReader { window in
                let isWide = window.size.width >= Self.wideWidth
                // Measured inside the record button's inset: the room the page itself has.
                GeometryReader { geometry in
                    ScrollView {
                        Group {
                            if isWide { wide } else { narrow }
                        }
                        .onChange(of: scenePhase) { if scenePhase == .active { engine.takeLastFromKeyboard() } }
                        .padding(.horizontal, 22)
                        .padding(.top, 14)
                        .padding(.bottom, isWide ? 18 : 8)
                        // As tall as the screen when it fits, so that the rows sit at the bottom; taller, and it scrolls.
                        .frame(minHeight: geometry.size.height, alignment: .top)
                    }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    // Always on screen, however long the last dictation is.
                    if !isWide {
                        recordButton
                            .padding(.horizontal, 22)
                            .padding(.top, 10)
                            .padding(.bottom, 12)
                            .background(Theme.ground)
                    }
                }
            }
            .background(Theme.ground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: HomeRouter.Page.self) { page in
                switch page {
                case .help: HelpView()
                }
            }
        }
        .tint(Theme.text)
    }

    // MARK: Layouts

    private var narrow: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            waveform.padding(.top, 18)
            hero.padding(.top, 30)
            Spacer(minLength: 32)
            rows
        }
    }

    private var wide: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            waveform.padding(.top, 18)
            HStack(alignment: .top, spacing: 36) {
                hero.frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    rows
                    recordButton.padding(.top, 18)
                }
                .frame(width: 290)
            }
            .padding(.top, 30)
            .frame(maxHeight: .infinity)
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    ThemeLabel("BetterWisper", color: Theme.text)
                    Spacer(minLength: 16)
                    status
                }
                VStack(alignment: .leading, spacing: 6) {
                    ThemeLabel("BetterWisper", color: Theme.text)
                    status
                }
            }
            if let message = engine.errorMessage {
                Text(message)
                    .font(Theme.font(15, relativeTo: .footnote))
                    .foregroundStyle(Theme.problem)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var status: some View {
        HStack(spacing: 7) {
            Circle().fill(statusColor).frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(statusLabel)
                .font(Theme.label())
                .tracking(Theme.labelTracking)
                .foregroundStyle(statusTextColor)
                .lineLimit(1)
                // Said as a sentence; the short capitals are for the eye.
                .accessibilityLabel(statusText)
                .accessibilityIdentifier("session-status")
        }
    }

    private var waveform: some View {
        StudioWaveform(levels: engine.levels, isLive: engine.state == .recording)
            .frame(height: 44)
    }

    // MARK: The words

    @ViewBuilder
    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch engine.state {
            case .recording:
                heading("Listening…").accessibilityIdentifier("try-it-text")
            case .transcribing:
                heading("Transcribing…").accessibilityIdentifier("try-it-text")
            case .idle:
                if engine.lastText.isEmpty {
                    heading("Say it.\nIt's typed.").accessibilityIdentifier("try-it-text")
                    secondaryLine("Works in every app, from the keyboard. Nothing leaves this iPhone.")
                } else {
                    ThemeLabel("Last dictation")
                    Text(engine.lastText)
                        .font(Theme.font(lastTextSize, .medium, relativeTo: .title2))
                        .foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("last-text")
                    copyButton.padding(.top, 4)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(Theme.font(46, .semibold, relativeTo: .largeTitle))
            .tracking(-1.4)
            .foregroundStyle(Theme.text)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func secondaryLine(_ text: String) -> some View {
        Text(text)
            .font(Theme.font(17))
            .foregroundStyle(Theme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// A long dictation is set smaller, so that more of it is on screen.
    private var lastTextSize: CGFloat {
        switch engine.lastText.count {
        case ...140: return 28
        case ...400: return 22
        default: return 18
        }
    }

    private var copyButton: some View {
        // "Copied" stands only for the text it was said about.
        let copied = copiedText == engine.lastText
        return Button {
            UIPasteboard.general.string = engine.lastText
            copiedText = engine.lastText
        } label: {
            HStack(spacing: 8) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc").font(.system(size: 12, weight: .semibold))
                ThemeLabel(copied ? "Copied" : "Copy", color: Theme.text)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 40)
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.text, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(DimWhenPressed())
        .accessibilityLabel(copied ? "Copied" : "Copy")
        .accessibilityIdentifier("copy-last-button")
    }

    // MARK: Rows

    private var rows: some View {
        VStack(spacing: 0) {
            // History and Dictionary go here, each a row like its neighbours.

            ThemeRule()
            NavigationLink(value: HomeRouter.Page.help) {
                ThemeRow(title: "Help", value: nil, symbol: "chevron.right")
            }
            .buttonStyle(DimWhenPressed())
            .accessibilityIdentifier("help-row")
            ThemeRule()
        }
    }

    private func outlined(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ThemeLabel(title, color: Theme.text)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.text, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(DimWhenPressed())
        .accessibilityLabel(title)
    }

    // MARK: Record

    private var recordButton: some View {
        let isRecording = engine.state == .recording
        let isOff = engine.state == .transcribing || engine.modelState != .ready
        return Button(action: toggleRecording) {
            HStack(spacing: 10) {
                Image(systemName: isRecording ? "stop.fill" : "mic.fill").font(.system(size: 17, weight: .semibold))
                Text(isRecording ? "STOP" : "TRY IT HERE")
                    .font(Theme.label(14, relativeTo: .callout))
                    .tracking(1.2)
            }
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 16))
            .opacity(isOff ? 0.4 : 1)
        }
        .buttonStyle(DimWhenPressed())
        .disabled(isOff)
        .accessibilityLabel(isRecording ? "Stop" : "Record")
        .accessibilityIdentifier("try-it-button")
    }

    private func toggleRecording() {
        if engine.state == .recording {
            engine.stopRecording()
        } else {
            Task { await engine.startRecording() }
        }
    }

    // MARK: What it says

    private var isLoadingModel: Bool {
        if case .downloading = engine.modelState, engine.state != .recording { return true }
        return false
    }

    /// For VoiceOver, and for the tests.
    private var statusText: String {
        if isLoadingModel { return "Loading the speech model…" }
        if case .failed = engine.modelState { return "The speech model could not be loaded" }
        switch engine.state {
        case .idle: return engine.modelState == .ready ? "Ready. The keyboard records by itself" : "Not ready yet"
        case .recording: return "Recording"
        case .transcribing: return "Transcribing"
        }
    }

    /// For the eye.
    private var statusLabel: String {
        if isLoadingModel { return "LOADING MODEL" }
        if case .failed = engine.modelState { return "MODEL FAILED" }
        switch engine.state {
        case .idle: return engine.modelState == .ready ? "READY" : "NOT READY"
        case .recording: return "RECORDING"
        case .transcribing: return "TRANSCRIBING"
        }
    }

    private var statusColor: Color {
        if isLoadingModel { return Theme.secondary }
        switch engine.state {
        case .idle: return engine.modelState == .ready ? Theme.ready : Theme.secondary
        case .recording, .transcribing: return Theme.accent
        }
    }

    private var statusTextColor: Color {
        if isLoadingModel { return Theme.secondary }
        switch engine.state {
        case .transcribing: return Theme.secondary
        case .idle: return engine.modelState == .ready ? Theme.ready : Theme.secondary
        case .recording: return Theme.accentText
        }
    }
}

extension KeepAlive {
    /// As Home's menu and its row say it.
    var choiceTitle: String {
        switch self {
        case .fifteenMinutes: return "15 min"
        case .oneHour: return "1 hour"
        case .untilTurnedOff: return "Always"
        }
    }
}

// MARK: - Pieces

/// A hairline across the page.
struct ThemeRule: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }
}

/// A title on the left, a small value and a symbol on the right.
struct ThemeRow: View {
    let title: String
    let value: String?
    let symbol: String

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(Theme.font(17, .medium))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            if let value { ThemeLabel(value) }
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.secondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

struct DimWhenPressed: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.55 : 1)
    }
}
