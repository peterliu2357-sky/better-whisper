import XCTest

/// The same journey on a real iPhone, where iOS really suspends apps and limits background work.
/// Run with `scripts/e2e-device.sh`: the Mac says the test sentence out loud every few seconds
/// and the iPhone has to sit where it can hear it.
///
/// The three failures seen on the first TestFlight build are what this looks for:
/// no text after stop, a record tap reopening the app while the session is on, and a dead stop button.
final class DeviceE2ETests: E2ECase {
    /// Long enough for the Mac to say the whole sentence at least once, whenever recording starts.
    private static let listenSeconds: TimeInterval = 11

    override func setUp() {
        continueAfterFailure = true
    }

    func testSetupThenDictateRepeatedly() throws {
        try setUpIfNeeded()
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)

        var facts: [String] = []
        func round(_ name: String, mustNotOpenApp: Bool) {
            let before = fieldText(field)
            let opened = startRecording(in: reminders)
            Thread.sleep(forTimeInterval: Self.listenSeconds)
            let peakWhileListening = waveform.stringValue
            recordButton.tap()
            let stateAfterStop = buttonState
            let stopped = Date()
            var text = ""
            while Date().timeIntervalSince(stopped) < 90 {
                let now = fieldText(field)
                if now != before, !now.isEmpty { text = String(now.dropFirst(now.hasPrefix(before) ? before.count : 0)); break }
                usleep(300_000)
            }
            let seconds = Date().timeIntervalSince(stopped)
            let fact = "\(name): appOpened=\(opened) waveformPeak=\(peakWhileListening) stateAfterStop=\(stateAfterStop) stopToText=\(String(format: "%.1f", seconds))s status=\"\(statusText)\" text=\"\(text)\""
            facts.append(fact)
            E2E.note(fact)
            XCTAssertFalse(text.isEmpty, "\(name): no text within 90 s of stop. Strip says: \(statusText)")
            XCTAssertTrue(text.localizedCaseInsensitiveContains("meeting") && text.containsChinese, "\(name): unexpected text: \(text)")
            XCTAssertNotEqual(stateAfterStop, "recording", "\(name): the stop tap did nothing")
            if mustNotOpenApp { XCTAssertFalse(opened, "\(name): the record tap reopened BetterWisper although the session was on") }
            waitForButtonState("idle", timeout: 30)
        }

        round("first dictation", mustNotOpenApp: false)
        for index in 2...4 { round("dictation \(index)", mustNotOpenApp: true) }

        // The way the phone is really used: leave, do something else, come back later.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 90)
        reminders.activate()
        field.tap()
        showStrip(in: reminders)
        round("after 90 s on the Home Screen", mustNotOpenApp: true)

        let (safari, address) = focusSafariField()
        showStrip(in: safari)
        let before = fieldText(address)
        let opened = startRecording(in: safari)
        Thread.sleep(forTimeInterval: Self.listenSeconds)
        let result = stopAndCollect(from: address, before: before, timeout: 90)
        E2E.note("in Safari: appOpened=\(opened) stopToText=\(String(format: "%.1f", result.seconds))s text=\"\(result.text)\"")
        XCTAssertFalse(opened, "In a second app the record tap reopened BetterWisper")
        assertIsTheSentence(result.text)

        // The journeys behind "the words stopped being inserted": each one is driven by screen position,
        // because the strip of a second keyboard process is not always readable, and judged by the field.
        func blindRound(_ name: String, in host: XCUIApplication, field: XCUIElement) {
            guard let point = Self.recordPoint else { return XCTFail("\(name): the record button's position is not known") }
            let button = host.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y))
            Thread.sleep(forTimeInterval: 2)
            let before = fieldText(field)
            button.tap()
            Thread.sleep(forTimeInterval: Self.listenSeconds)
            button.tap()
            let stopped = Date()
            while fieldText(field) == before, Date().timeIntervalSince(stopped) < 90 { usleep(300_000) }
            let now = fieldText(field)
            let text = String(now.dropFirst(now.hasPrefix(before) ? before.count : 0))
            E2E.note("\(name): stopToText=\(String(format: "%.1f", Date().timeIntervalSince(stopped)))s text=\"\(text)\"")
            XCTAssertTrue(text.localizedCaseInsensitiveContains("meeting") && text.containsChinese, "\(name): expected the sentence, got: \(text)")
        }

        reminders.activate()
        let again = remindersFieldAfterReturning(from: true)
        blindRound("back in the first app", in: reminders, field: again)

        app.activate()
        let own = app.descendants(matching: .any).matching(identifier: "scratch-field").firstMatch
        if own.waitForExistence(timeout: 10) {
            own.scrollToAndTap(in: app)
            blindRound("BetterWisper's own field", in: app, field: own)
        } else {
            XCTFail("BetterWisper's own text field did not show")
        }

        reminders.activate()
        let third = remindersFieldAfterReturning(from: true)
        blindRound("first app after BetterWisper's own field", in: reminders, field: third)

        switchToSystemKeyboardAndBack(in: reminders)
        blindRound("after switching to the system keyboard and back", in: reminders, field: third)

        // The delete key and Undo, on whatever text is there now.
        let full = fieldText(third)
        let delete = keyboard.descendants(matching: .any).matching(identifier: "delete-button").firstMatch
        if delete.waitForExistence(timeout: 5) {
            for _ in 1...3 { delete.tap() }
            Thread.sleep(forTimeInterval: 0.6)
            XCTAssertEqual(fieldText(third), String(full.dropLast(3)), "Three taps on delete did not remove three characters")
        } else {
            E2E.note("delete key not readable on this strip, not checked")
        }
    }

    // MARK: - Setup

    private func setUpIfNeeded() throws {
        app.launch()
        if app.buttons["Turn on"].waitForExistence(timeout: 5) || app.buttons["Turn off"].exists {
            E2E.note("already set up, skipping onboarding")
            return
        }
        XCTAssertTrue(app.staticTexts["Set up BetterWisper"].waitForExistence(timeout: 10), "Neither onboarding nor Home appeared")

        if app.buttons["Allow"].firstMatch.exists {
            app.buttons["Allow"].firstMatch.tap()
            let alert = E2E.springboard.alerts.firstMatch
            if alert.waitForExistence(timeout: 5) {
                let byIdentifier = alert.buttons["kTCCServiceMicrophone-allow-button"].firstMatch
                // The allowing button is the last one, in every language.
                (byIdentifier.exists ? byIdentifier : alert.buttons.element(boundBy: alert.buttons.count - 1)).tap()
            }
        }

        if app.buttons["Download"].firstMatch.exists { app.buttons["Download"].firstMatch.tap() }
        // 626 MB on a real iPhone, then the first load compiles the model for this chip.
        XCTAssertTrue(app.staticTexts["Speech model ready"].waitForExistence(timeout: 2400), "The speech model never became ready")

        let instructions = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Add New Keyboard'")).firstMatch
        E2E.note("onboarding instructions: \(instructions.exists ? instructions.label : "none")")
        app.buttons["Open Settings"].firstMatch.scrollToAndTap(in: app)
        try addKeyboardFromTheAppsSettingsPage()

        app.activate()
        XCTAssertTrue(app.staticTexts["Speech model ready"].waitForExistence(timeout: 300), "After coming back from Settings the model step is not done")
        app.buttons["Start dictating"].firstMatch.scrollToAndTap(in: app)
        XCTAssertTrue(app.buttons["Turn on"].waitForExistence(timeout: 5) || app.buttons["Turn off"].exists, "Home did not appear")
    }

    /// On a real iPhone "Open Settings" lands on BetterWisper's own page, which has a Keyboards row
    /// with two switches: the keyboard itself, then Allow Full Access.
    private func addKeyboardFromTheAppsSettingsPage() throws {
        let settings = E2E.settings
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10), "Settings did not open")
        sleep(2)
        E2E.note("Settings opened on: \(settings.navigationBars.firstMatch.identifier)")
        let keyboards = settings.cells.containing(NSPredicate(format: "label IN {'Keyboards', '键盘', '鍵盤'}")).firstMatch
        guard keyboards.waitForExistence(timeout: 5) else {
            E2E.note("no Keyboards row on the page Settings opened; hierarchy:\n\(settings.debugDescription)")
            throw XCTSkip("Settings did not open on BetterWisper's page with a Keyboards row. What onboarding tells the user does not match this iPhone.")
        }
        keyboards.tap()
        let switches = settings.switches
        XCTAssertTrue(switches.firstMatch.waitForExistence(timeout: 5), "No keyboard switch")
        if switches.element(boundBy: 0).stringValue == "0" { switches.element(boundBy: 0).switches.firstMatch.tap() }
        sleep(1)
        XCTAssertGreaterThanOrEqual(switches.count, 2, "No Allow Full Access switch")
        if switches.element(boundBy: 1).stringValue == "0" {
            switches.element(boundBy: 1).switches.firstMatch.tap()
            let alert = settings.alerts.firstMatch
            if alert.waitForExistence(timeout: 5) { alert.buttons.element(boundBy: alert.buttons.count - 1).tap() }
        }
        sleep(2)
        E2E.note("keyboard switches after setup: \((0..<switches.count).map { "\(switches.element(boundBy: $0).label)=\(switches.element(boundBy: $0).stringValue)" })")
    }
}
