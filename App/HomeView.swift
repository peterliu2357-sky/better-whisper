import SwiftUI
import UIKit
import WisperCore

struct HomeView: View {
    @EnvironmentObject private var engine: DictationEngine
    @State private var keepAlive = SharedStore.appGroup.keepAlive
    @State private var scratch = ""
    @State private var copiedText: String?
    @State private var recordsKeyStrokes = SharedStore.appGroup.recordsKeyStrokes
    @State private var keyStrokes = SharedStore.appGroup.keyStrokeCount
    @State private var diagnostics = SharedStore.appGroup.diagnosticsText
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Circle().fill(statusColor).frame(width: 10, height: 10)
                        // Inside the row, not a row of its own: a row that comes and goes when a recording
                        // starts or ends makes the list jump back to its top.
                        VStack(alignment: .leading, spacing: 2) {
                            Text(statusText)
                                .accessibilityIdentifier("session-status")
                                .accessibilityValue(engine.liveActivityIsShown ? "Shown on the Lock Screen" : "")
                            if engine.state == .recording {
                                Text("Swipe back to the app you were typing in.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            if let message = engine.errorMessage {
                                Text(message).font(.footnote).foregroundStyle(.red)
                            }
                        }
                        Spacer()
                        if engine.state == .asleep {
                            Button("Turn on") { Task { await engine.wake() } }.buttonStyle(.bordered)
                        } else if engine.state == .warm {
                            Button("Turn off") { engine.sleep() }.buttonStyle(.bordered)
                        }
                    }
                    if engine.state != .asleep {
                        Text(sessionEndText)
                            .font(.footnote).foregroundStyle(.secondary)
                            .accessibilityIdentifier("session-end")
                    }
                    Picker("Keep session on", selection: $keepAlive) {
                        ForEach(KeepAlive.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("keep-alive-picker")
                    .onChange(of: keepAlive) { SharedStore.appGroup.keepAlive = keepAlive }
                    if case .downloading = engine.modelState {
                        Text("The first load after installing or updating can take a couple of minutes; after that it takes seconds. You can switch to another app and dictate meanwhile: your words are inserted as soon as the model is ready.")
                            .font(.footnote).foregroundStyle(.secondary)
                            .accessibilityIdentifier("model-loading-note")
                    }
                } header: {
                    Text("Dictation session")
                } footer: {
                    Text("To turn the session on without looking for the app, add the shortcut \"Start dictation session\" to the Action Button or Back Tap. While the session is on, the keyboard can record from any app. Choose how long it stays on after your last dictation. Staying on longer uses more battery, and iOS shows the microphone indicator the whole time.")
                }

                Section {
                    ShareLink("Share diagnostics log", item: diagnostics)
                        .accessibilityIdentifier("share-diagnostics")
                } footer: {
                    Text("If dictation misbehaves, send this log. It lists what the app and the keyboard did, with no audio and no transcribed text. While typing is recorded (the switch at the end of this page), it also has the keys you typed.")
                }

                Section("Try it") {
                    Button(action: toggleRecording) {
                        Label(engine.state == .recording ? "Stop" : "Record", systemImage: engine.state == .recording ? "stop.circle.fill" : "mic.circle.fill")
                    }
                    .disabled(engine.state == .transcribing || engine.modelState != .ready)
                    VStack(alignment: .leading, spacing: 8) {
                        if engine.state == .recording {
                            WaveformView(levels: engine.levels).foregroundStyle(.red)
                        }
                        Text(tryItText).foregroundStyle(engine.state == .recording ? .secondary : .primary)
                            .accessibilityIdentifier(showsLastText ? "last-text" : "try-it-text")
                        if !engine.lastDiagnostics.isEmpty {
                            Text("Last dictation: \(engine.lastDiagnostics)")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    // Always in the list, for the same reason.
                    Button {
                        UIPasteboard.general.string = engine.lastText
                        copiedText = engine.lastText
                    } label: {
                        // "Copied" stands only for the text it was said about.
                        Label(showsLastText && copiedText == engine.lastText ? "Copied" : "Copy", systemImage: showsLastText && copiedText == engine.lastText ? "checkmark" : "doc.on.doc")
                    }
                    .disabled(!showsLastText)
                    .accessibilityIdentifier("copy-last-button")
                    TextField("Or test the keyboard here", text: $scratch, axis: .vertical)
                        .accessibilityIdentifier("scratch-field")
                    #if DEBUG
                    if QuietField.isWanted { QuietField().frame(height: 44) }
                    #endif
                }

                LabSection()

                Section {
                    Toggle("Record typing diagnostics", isOn: $recordsKeyStrokes)
                        .accessibilityIdentifier("record-typing")
                        .onChange(of: recordsKeyStrokes) {
                            SharedStore.appGroup.recordsKeyStrokes = recordsKeyStrokes
                            readDiagnostics()
                        }
                    // Always there: a list that changes length under the finger jumps, and takes the switch off the screen.
                    Button("Clear \(keyStrokes) recorded keys", role: .destructive) {
                        SharedStore.appGroup.clearKeyStrokes()
                        readDiagnostics()
                    }
                    .disabled(keyStrokes == 0)
                    .accessibilityIdentifier("clear-typing")
                } footer: {
                    Text("Helps find out why wrong letters come out. While this is on, the BetterWisper keyboard records which keys you type in any app, where your finger was and when, so what you wrote can be read from it. Fields that say they are for a password, a code, a card or numbers only are left out. The last \(SharedStore.mostKeyStrokes) keys stay on this iPhone. Nobody gets them unless you share the diagnostics log. Turning this off deletes them.")
                }
            }
            .navigationTitle("BetterWisper")
            // The keyboard writes while another app is in front, or this one's own field has the cursor.
            .onChange(of: scenePhase) { readDiagnostics() }
            .onChange(of: scratch) { Task { try? await Task.sleep(for: .seconds(1.5)); readDiagnostics() } }
        }
    }

    private func readDiagnostics() {
        let store = SharedStore.appGroup
        keyStrokes = store.keyStrokeCount
        diagnostics = store.diagnosticsText
    }

    private func toggleRecording() {
        if engine.state == .recording {
            engine.stopRecording()
        } else {
            Task {
                await engine.wake()
                engine.startRecording(forKeyboard: false)
            }
        }
    }

    /// The last dictation is on screen, not a recording in progress or the placeholder.
    private var showsLastText: Bool {
        (engine.state == .asleep || engine.state == .warm) && !engine.lastText.isEmpty
    }

    private var tryItText: String {
        switch engine.state {
        case .recording: return "Listening…"
        case .transcribing: return "Transcribing…"
        case .asleep, .warm: return engine.lastText.isEmpty ? "Your words appear here." : engine.lastText
        }
    }

    private var sessionEndText: String {
        // Depends on `keepAlive` and `engine.lastUse`, so it follows both.
        guard let end = keepAlive.sessionEnd(after: engine.lastUse, minute: DictationEngine.minute) else {
            return "Stays on until you turn it off."
        }
        return "Turns off at \(end.formatted(date: .omitted, time: .shortened)) unless you dictate before then."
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
