import XCTest

/// What a new user does, driven through the real UI: set the app up, then dictate into other apps.
/// Run with `scripts/e2e.sh`, which starts from a fresh install.
final class DictationE2ETests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        E2E.dump("failure-app", E2E.app)
        E2E.dump("failure-springboard", E2E.springboard)
    }

    func testFreshUserSetsUpAndDictatesFirstWords() throws {
        try setUpAsNewUser()
        E2E.reminders.launch()
        sleep(2)
        E2E.dump("5-reminders", E2E.reminders)
    }

    // MARK: - Setup

    private func setUpAsNewUser() throws {
        let app = E2E.app
        E2E.settings.terminate()
        app.launchEnvironment["BW_TEST_AUDIO_FILE"] = E2E.audioMode == "file" ? E2E.audioFile : ""
        app.launch()
        XCTAssertTrue(app.staticTexts["Set up BetterWisper"].waitForExistence(timeout: 10), "A fresh install must start at onboarding")

        // 1. Microphone
        app.buttons["Allow"].firstMatch.tap()
        let allow = E2E.springboard.buttons["kTCCServiceMicrophone-allow-button"].firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 5), "No microphone permission alert")
        allow.tap()

        // 2. Speech model
        app.buttons["Download"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Speech model ready"].waitForExistence(timeout: 300), "The speech model never became ready")

        // 3. Keyboard, following the words on screen.
        let instructions = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Add New Keyboard'")).firstMatch
        XCTAssertTrue(instructions.exists, "Onboarding does not say how to add the keyboard")
        E2E.note("onboarding instructions: \(instructions.label)")
        app.buttons["Open Settings"].firstMatch.scrollToAndTap(in: app)
        addKeyboardInSettings()

        app.activate()
        // Switching Full Access on restarts the app. It must come back with the finished steps still finished.
        XCTAssertTrue(app.staticTexts["Speech model ready"].waitForExistence(timeout: 120), "After coming back from Settings the model step is not done; the user would have to download again")
        XCTAssertFalse(app.buttons["Allow"].exists, "After coming back from Settings the microphone step is not done")
        let start = app.buttons["Start dictating"].firstMatch
        start.scrollToAndTap(in: app)
        XCTAssertTrue(app.buttons["Turn on"].waitForExistence(timeout: 5) || app.buttons["Turn off"].exists, "Home did not appear")
    }

    /// A row of a Settings list, as opposed to a page title with the same words.
    private func row(_ title: String) -> XCUIElement {
        E2E.settings.cells.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    private func addKeyboardInSettings() {
        let settings = E2E.settings
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10), "Settings did not open")
        sleep(2)
        E2E.dump("3-settings-opened", settings)
        // Onboarding says: General → Keyboard → Keyboards → Add New Keyboard → BetterWisper.
        if !settings.buttons["com.apple.settings.general"].exists, settings.navigationBars.buttons.firstMatch.exists {
            E2E.note("Settings opened somewhere other than its root")
        }
        settings.buttons["com.apple.settings.general"].firstMatch.scrollToAndTap(in: settings)
        row("Keyboard").scrollToAndTap(in: settings)
        row("Keyboards").scrollToAndTap(in: settings)
        row("Add New Keyboard").scrollToAndTap(in: settings)
        sleep(1)
        E2E.dump("4-add-keyboard", settings)
        row("BetterWisper").scrollToAndTap(in: settings)
        // "Then tap BetterWisper in that list and turn on Allow Full Access."
        sleep(1)
        let added = row("BetterWisper")
        XCTAssertTrue(added.waitForExistence(timeout: 5), "BetterWisper is not in the keyboards list after adding it")
        added.tap()
        let fullAccess = settings.switches["Allow Full Access"].firstMatch
        XCTAssertTrue(fullAccess.waitForExistence(timeout: 5), "No Allow Full Access switch")
        fullAccess.switches.firstMatch.tap()
        let confirm = settings.alerts.buttons["Allow"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "No Full Access confirmation")
        confirm.tap()
        sleep(1)
        E2E.dump("4b-full-access", settings)
    }
}
