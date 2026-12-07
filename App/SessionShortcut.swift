import AppIntents
import WisperCore

/// "Start dictation session": for the Action Button, Back Tap, Siri or a Shortcuts automation.
/// iOS only lets an app start the microphone while it is on screen, so the shortcut opens
/// BetterWisper; after that the keyboard records from any app without leaving it.
struct StartDictationSessionIntent: AppIntent {
    static let title: LocalizedStringResource = "Start dictation session"
    static let description = IntentDescription("Opens BetterWisper and turns the dictation session on, so the keyboard can record from any app.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        // The app may have been launched for this: its engine exists a moment after the scene does.
        for _ in 0..<50 where DictationEngine.current == nil {
            try? await Task.sleep(for: .milliseconds(100))
        }
        await DictationEngine.current?.turnOnFromShortcut()
        return .result()
    }
}

struct BetterWisperShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartDictationSessionIntent(),
            phrases: ["Start \(.applicationName) dictation", "Turn on \(.applicationName)"],
            shortTitle: "Start dictation session",
            systemImageName: "mic.circle.fill"
        )
    }
}
