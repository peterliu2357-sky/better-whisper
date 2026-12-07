import SwiftUI
import WisperCore

@main
struct BetterWisperApp: App {
    @StateObject private var engine = DictationEngine()
    @AppStorage("onboardingDone") private var onboardingDone = false

    var body: some Scene {
        WindowGroup {
            Group {
                if onboardingDone {
                    HomeView()
                } else {
                    OnboardingView { onboardingDone = true }
                }
            }
            .environmentObject(engine)
            // iOS restarts the app when Full Access is switched on, in the middle of onboarding.
            // The model step must not go back to "Download" after that.
            .task { if onboardingDone || DictationEngine.modelWasDownloaded { await engine.loadModel() } }
            .onOpenURL { url in
                if url == SharedConfig.recordURL {
                    Task { await engine.startFromKeyboard() }
                } else if url == SharedConfig.sessionOnURL {
                    Task { await engine.turnOnFromShortcut() }
                }
            }
        }
    }
}
