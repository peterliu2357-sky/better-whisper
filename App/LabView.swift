import Speech
import SwiftUI
import WhisperKit
import WisperCore

/// Switches for the experiment in which the keyboard records and transcribes by itself.
struct LabSection: View {
    static let modes = ["", "record", "sf:zh-CN", "analyzer:zh-CN", "whisper:tiny", "whisper:base", "whisper:small_216MB", "whisper:large-v3-v20240930_626MB"]
    @State private var mode = SharedStore.appGroup.labMode
    @State private var note = ""
    @State private var isWorking = false
    @Environment(\.scenePhase) private var scenePhase

    static func title(_ mode: String) -> String {
        switch mode {
        case "": "Off"
        case "record": "Record only (no transcription)"
        case "sf:zh-CN": "Apple dictation, Chinese"
        case "analyzer:zh-CN": "Apple's newer recognizer, Chinese"
        case "whisper:tiny": "Whisper tiny"
        case "whisper:base": "Whisper base"
        case "whisper:small_216MB": "Whisper small"
        case "whisper:large-v3-v20240930_626MB": "Whisper large v3 turbo (as the app)"
        default: mode
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Keyboard records by itself", selection: $mode) {
                ForEach(Self.modes, id: \.self) { Text(Self.title($0)).tag($0) }
            }
            .pickerStyle(.menu)
            .tint(Theme.accent)
            .frame(minHeight: 48)
            .accessibilityIdentifier("lab-mode")
            .onChange(of: mode) {
                // Not when the change is the keyboard's own, read from the store.
                guard SharedStore.appGroup.labMode != mode else { return }
                SharedStore.appGroup.labMode = mode
                SharedStore.appGroup.labNote = ""
                SharedStore.appGroup.labAttempt = nil
                note = ""
            }
            Button { Task { await prepare() } } label: {
                Text("Prepare what this needs")
                    .font(Theme.font(17, .medium))
                    .foregroundStyle(isWorking || mode.isEmpty ? Theme.secondary : Theme.text)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .disabled(isWorking || mode.isEmpty)
            .accessibilityIdentifier("lab-prepare")
            Text(note)
                .font(Theme.font(14, relativeTo: .footnote)).foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("lab-note")
            Text("An experiment, never tried on a real iPhone. The keyboard records through a hidden web page instead of opening the app, and transcribes in the keyboard. Choose a way, tap Prepare, wait for \"ready\", then dictate from the keyboard in another app. Needs Full Access. If it fails or iOS ends the keyboard, this turns itself off and the app records as before.")
                .font(Theme.font(14, relativeTo: .footnote)).foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { read() }
        .onChange(of: scenePhase) { read() }
    }

    /// The keyboard turns the experiment off when it went wrong.
    private func read() {
        let store = SharedStore.appGroup
        if store.labMode != mode { mode = store.labMode }
        if !store.labNote.isEmpty { note = store.labNote }
    }

    private func prepare() async {
        isWorking = true
        defer { isWorking = false }
        let parts = mode.split(separator: ":", maxSplits: 1).map(String.init)
        do {
            switch parts.first {
            case "sf":
                let status = await withCheckedContinuation { done in SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0) } }
                let recognizer = SFSpeechRecognizer(locale: Locale(identifier: parts[1]))
                note = "ready: permission \(status.rawValue), available \(recognizer?.isAvailable ?? false), on device \(recognizer?.supportsOnDeviceRecognition ?? false)"
            case "analyzer":
                guard #available(iOS 26, *) else { note = "failed: needs iOS 26"; return }
                let status = await withCheckedContinuation { done in SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0) } }
                guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: parts[1])) else { note = "failed: locale not supported"; return }
                let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
                if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                    note = "installing the model…"
                    try await request.downloadAndInstall()
                }
                note = "ready: permission \(status.rawValue), model for \(locale.identifier) installed"
            case "whisper":
                let variant = parts[1]
                let store = SharedStore.appGroup
                let target = store.labModels.appendingPathComponent(variant, isDirectory: true)
                if !FileManager.default.fileExists(atPath: target.appendingPathComponent("AudioEncoder.mlmodelc").path) {
                    note = "downloading \(variant)…"
                    let folder = try await WhisperKit.download(variant: variant) { progress in
                        // A late report of progress does not write over what came after the download.
                        Task { @MainActor in if note.hasPrefix("downloading") { note = "downloading \(variant) \(Int(progress.fractionCompleted * 100)) %" } }
                    }
                    note = "copying \(variant) to where the keyboard can load it…"
                    try FileManager.default.createDirectory(at: store.labModels, withIntermediateDirectories: true)
                    try? FileManager.default.removeItem(at: target)
                    try FileManager.default.copyItem(at: folder, to: target)
                }
                // The first load of a model on an iPhone is the long one (20 s for small on the iPhone Duo): iOS
                // prepares it for the Neural Engine and keeps that. Done here, the keyboard need not wait for it.
                note = "preparing \(variant) for this iPhone, the first time takes a while…"
                let began = Date()
                try await Transcriber().prepare(folder: target)
                store.log(.app, "lab: \(variant) loaded once in the app in \(String(format: "%.1f", Date().timeIntervalSince(began))) s")
                note = "ready: \(variant) is where the keyboard can load it"
            default:
                note = "ready"
            }
        } catch {
            note = "failed: \(error.localizedDescription)"
        }
        SharedStore.appGroup.log(.app, "lab: prepare \(mode): \(note)")
    }
}
