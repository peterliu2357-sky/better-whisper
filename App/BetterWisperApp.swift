import SwiftUI
import WisperCore

@main
struct BetterWisperApp: App {
    @StateObject private var engine = DictationEngine()
    @StateObject private var router = HomeRouter()
    @AppStorage("onboardingDone") private var onboardingDone = false
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if DEBUG
        // The end-to-end tests choose how the keyboard records by itself, or that it does not.
        if let mode = ProcessInfo.processInfo.environment["BW_LAB_MODE"] { SharedStore.appGroup.labMode = mode; SharedStore.appGroup.labAttempt = nil; SharedStore.appGroup.labNote = "" }
        #endif
    }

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
            .onOpenURL { url in
                if url == SharedConfig.recordURL {
                    // The keyboard brought the app to the front from another app: show Home, which says that it
                    // records and to swipe back. Not when the app was in front already: then the user is typing
                    // in the app's own field, on Help, and stays there.
                    if scenePhase != .active { router.path = [] }
                    Task { await engine.startFromKeyboard() }
                } else if url == SharedConfig.sessionOnURL {
                    Task { await engine.turnOnFromShortcut() }
                }
            }
        }
    }
}

/// Which page is on top of Home.
@MainActor
final class HomeRouter: ObservableObject {
    enum Page: Hashable { case help }
    @Published var path: [Page] = []
}
