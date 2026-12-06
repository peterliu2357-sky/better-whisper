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
            .task { if onboardingDone { await engine.loadModel() } }
            .onOpenURL { url in
                guard url == SharedConfig.recordURL else { return }
                Task {
                    await engine.wake()
                    await engine.loadModel()
                    engine.startRecording()
                }
            }
        }
    }
}
