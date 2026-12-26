import SwiftUI
import WisperCore

@main
struct BetterWisperApp: App {
    @StateObject private var engine = DictationEngine()
    @StateObject private var router = HomeRouter()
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
            .environmentObject(router)
            // iOS restarts the app when Full Access is switched on, in the middle of onboarding.
            // The model step must not go back to "Download" after that.
            .task { if onboardingDone || DictationEngine.modelWasDownloaded { await engine.loadModel() } }
        }
    }
}

/// Which page is on top of Home.
@MainActor
final class HomeRouter: ObservableObject {
    enum Page: Hashable { case help }
    @Published var path: [Page] = []
}
