import AVFoundation
import SwiftUI
import WisperCore

struct OnboardingView: View {
    let onFinish: () -> Void

    @EnvironmentObject private var engine: DictationEngine
    @Environment(\.scenePhase) private var scenePhase
    @State private var micGranted = AVAudioApplication.shared.recordPermission == .granted
    @State private var keyboardReady = SharedStore.appGroup.keyboardHasFullAccess

    private var modelReady: Bool { engine.modelState == .ready }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Three steps and you can dictate in any app, in 中文, English, or both in one sentence. Everything runs on your iPhone.")
                        .foregroundStyle(.secondary)
                }
                Section("1. Microphone") {
                    StepRow(done: micGranted, title: "Allow microphone access") {
                        Button("Allow") {
                            Task { micGranted = await AVAudioApplication.requestRecordPermission() }
                        }
                    }
                }
                Section("2. Speech model") {
                    StepRow(done: modelReady, title: modelTitle) {
                        switch engine.modelState {
                        case .notLoaded, .failed:
                            Button("Download") { Task { await engine.loadModel() } }
                        case .downloading(let fraction):
                            ProgressView(value: fraction).frame(width: 80)
                        case .ready:
                            EmptyView()
                        }
                    }
                }
                Section {
                    StepRow(done: keyboardReady, title: "Add the BetterWisper keyboard and turn on Allow Full Access") {
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                    }
                } header: {
                    Text("3. Keyboard")
                } footer: {
                    Text("In Settings: General → Keyboard → Keyboards → Add New Keyboard → BetterWisper. Then tap BetterWisper in that list and turn on Allow Full Access. Full Access lets the keyboard talk to this app. Nothing leaves your iPhone. Last, switch to the BetterWisper keyboard once in any text field so this step can turn green.")
                }
                Section {
                    Button("Start dictating", action: onFinish)
                        .frame(maxWidth: .infinity)
                        .disabled(!(micGranted && modelReady))
                }
            }
            .navigationTitle("Set up BetterWisper")
        }
        .onChange(of: scenePhase) {
            keyboardReady = SharedStore.appGroup.keyboardHasFullAccess
        }
        // The download and first model load take minutes and stop if the screen locks.
        .onChange(of: modelReady, initial: true) {
            UIApplication.shared.isIdleTimerDisabled = !modelReady
        }
    }

    private var modelTitle: String {
        switch engine.modelState {
        case .notLoaded: return "Download the speech model (about 630 MB, Wi-Fi recommended)"
        case .downloading(let fraction): return fraction < 1 ? "Downloading…" : "Preparing the model. The first time takes a few minutes."
        case .ready: return "Speech model ready"
        case .failed(let message): return "Download failed: \(message)"
        }
    }
}

private struct StepRow<Action: View>: View {
    let done: Bool
    let title: String
    @ViewBuilder let action: () -> Action

    var body: some View {
        HStack {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(done ? .green : .secondary)
            Text(title)
            Spacer()
            if !done { action().buttonStyle(.bordered) }
        }
    }
}
