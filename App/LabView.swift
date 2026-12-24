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

    var body: some View {
        Section {
            Picker("Keyboard records by itself", selection: $mode) {
                ForEach(Self.modes, id: \.self) { Text($0.isEmpty ? "Off" : $0).tag($0) }
            }
            .accessibilityIdentifier("lab-mode")
            .onChange(of: mode) { SharedStore.appGroup.labMode = mode }
            Button("Prepare what this needs") { Task { await prepare() } }
                .disabled(isWorking || mode.isEmpty)
                .accessibilityIdentifier("lab-prepare")
            Text(note).font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("lab-note")
        } header: {
            Text("Experiment")
        } footer: {
            Text("The keyboard records through a hidden web page instead of opening the app, and transcribes in the keyboard. Needs Full Access and the microphone permission.")
        }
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
                        Task { @MainActor in note = "downloading \(variant) \(Int(progress.fractionCompleted * 100)) %" }
                    }
                    try FileManager.default.createDirectory(at: store.labModels, withIntermediateDirectories: true)
                    try? FileManager.default.removeItem(at: target)
                    try FileManager.default.copyItem(at: folder, to: target)
                }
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
