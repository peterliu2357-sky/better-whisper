import SwiftUI
import WisperCore

struct HomeView: View {
    @EnvironmentObject private var engine: DictationEngine
    @State private var languageMode = SharedStore.appGroup.languageMode
    @State private var scratch = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Circle().fill(statusColor).frame(width: 10, height: 10)
                        Text(statusText)
                        Spacer()
                        if engine.state == .asleep {
                            Button("Turn on") { Task { await engine.wake() } }.buttonStyle(.bordered)
                        } else if engine.state == .warm {
                            Button("Turn off") { engine.sleep() }.buttonStyle(.bordered)
                        }
                    }
                    if engine.state == .recording {
                        Text("Recording. Swipe back to the app you were typing in.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if case .downloading = engine.modelState {
                        Text("The first load after installing or updating can take a couple of minutes; after that it takes seconds. You can switch to another app and dictate meanwhile: your words are inserted as soon as the model is ready.")
                            .font(.footnote).foregroundStyle(.secondary)
                            .accessibilityIdentifier("model-loading-note")
                    }
                    if let message = engine.errorMessage {
                        Text(message).font(.footnote).foregroundStyle(.red)
                    }
                } header: {
                    Text("Dictation session")
                } footer: {
                    Text("While the session is on, the keyboard can record from any app. It turns itself off 10 minutes after your last dictation.")
                }

                Section("Language") {
                    Picker("Language", selection: $languageMode) {
                        ForEach(LanguageMode.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: languageMode) { SharedStore.appGroup.languageMode = languageMode }
                }

                Section {
                    ShareLink("Share diagnostics log", item: SharedStore.appGroup.logText)
                } footer: {
                    Text("If dictation misbehaves, send this log. It lists what the app and the keyboard did, with no audio and no transcribed text.")
                }

                Section("Try it") {
                    Button(action: toggleRecording) {
                        Label(engine.state == .recording ? "Stop" : "Record", systemImage: engine.state == .recording ? "stop.circle.fill" : "mic.circle.fill")
                    }
                    .disabled(engine.state == .transcribing || engine.modelState != .ready)
                    if engine.state == .recording {
                        WaveformView(levels: engine.levels).foregroundStyle(.red)
                    }
                    Text(previewText).foregroundStyle(engine.state == .recording ? .secondary : .primary)
                    if !engine.lastDiagnostics.isEmpty {
                        Text("Last dictation: \(engine.lastDiagnostics)")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    TextField("Or test the keyboard here", text: $scratch, axis: .vertical)
                        .accessibilityIdentifier("scratch-field")
                }
            }
            .navigationTitle("BetterWisper")
        }
    }

    private func toggleRecording() {
        if engine.state == .recording {
            engine.stopRecording()
        } else {
            Task {
                await engine.wake()
                engine.startRecording()
            }
        }
    }

    private var previewText: String {
        switch engine.state {
        case .recording: return engine.partialText.isEmpty ? "Listening…" : engine.partialText
        case .transcribing: return "Transcribing…"
        case .asleep, .warm: return engine.lastText.isEmpty ? "Your words appear here." : engine.lastText
        }
    }

    private var statusText: String {
        if case .downloading = engine.modelState, engine.state != .recording { return "Loading the speech model…" }
        switch engine.state {
        case .asleep: return "Off"
        case .warm: return "On, ready for the keyboard"
        case .recording: return "Recording"
        case .transcribing: return "Transcribing"
        }
    }

    private var statusColor: Color {
        switch engine.state {
        case .asleep: return .gray
        case .warm: return .green
        case .recording: return .red
        case .transcribing: return .orange
        }
    }
}
