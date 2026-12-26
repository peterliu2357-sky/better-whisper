import XCTest

/// The experiment: the keyboard records through a hidden web page and transcribes by itself, while the app
/// is not even running. `BW_LAB_MODES` lists the ways to try, such as "record,sf:zh-CN,whisper:tiny".
/// On a simulator the Mac's microphone is the iPhone's, so the room has to hear the Mac speak.
final class InKeyboardE2ETests: E2ECase {
    func testKeyboardRecordsAndTranscribesByItself() throws {
        let modes = (E2E.environment["BW_LAB_MODES"] ?? "").split(separator: ",").map(String.init)
        try XCTSkipIf(modes.isEmpty, "No BW_LAB_MODES given")
        continueAfterFailure = true
        addTeardownBlock { [app] in
            // Leave the keyboard as it normally is.
            app.terminate()
            app.launchEnvironment["BW_LAB_MODE"] = ""
            app.launch()
            app.launchEnvironment["BW_LAB_MODE"] = nil
        }
        for mode in modes {
            app.terminate()
            app.launchEnvironment["BW_LAB_MODE"] = mode
            app.launch()
            showHelp()
            app.buttons["lab-prepare"].firstMatch.scrollToAndTap(in: app)
            let alert = E2E.springboard.alerts.firstMatch
            if alert.waitForExistence(timeout: 4) { alert.buttons.element(boundBy: alert.buttons.count - 1).tap() }
            let note = app.staticTexts["lab-note"].firstMatch
            let deadline = Date().addingTimeInterval(2400)
            while Date() < deadline, !(note.label.hasPrefix("ready") || note.label.hasPrefix("failed")) { sleep(1) }
            E2E.note("lab \(mode): prepare says \"\(note.label)\"")
            XCTAssertTrue(note.label.hasPrefix("ready"), "\(mode): could not be prepared: \(note.label)")
            // Not suspended, not in the background: gone. Whatever text arrives, the keyboard made it.
            app.terminate()

            let (reminders, field) = focusRemindersField()
            showStrip(in: reminders)
            for round in 1...3 {
                let before = fieldText(field)
                recordButton.tap()
                waitForButtonState("recording", timeout: 10)
                #if targetEnvironment(simulator)
                speak()
                #else
                // The Mac says the sentence every 9 s.
                Thread.sleep(forTimeInterval: 11)
                #endif
                let peak = waveform.stringValue
                // By its place on the screen: while the keyboard itself records, a tap sent to the button through
                // the keyboard's process does not arrive on the iPhone Duo simulator. A finger's does.
                if let point = Self.recordPoint {
                    reminders.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
                } else {
                    recordButton.tap()
                }
                let stopped = Date()
                var text = ""
                // Until there is text, or the strip is idle again and says why there is none.
                while Date().timeIntervalSince(stopped) < 60 {
                    let now = fieldText(field)
                    if now != before, !now.isEmpty { text = String(now.dropFirst(now.hasPrefix(before) ? before.count : 0)); break }
                    if Date().timeIntervalSince(stopped) > 2, buttonState == "idle" { break }
                    usleep(200_000)
                }
                let result = (text: text, seconds: Date().timeIntervalSince(stopped))
                #if targetEnvironment(simulator)
                // A simulator's web page hears a steady tone, not the Mac. A transcriber that ran and found no speech did its part.
                let ran = !text.isEmpty || (mode != "record" && statusText == "No speech was recognized.")
                XCTAssertTrue(ran, "\(mode) round \(round): no text. Strip says: \(statusText)")
                #else
                XCTAssertFalse(text.isEmpty, "\(mode) round \(round): no text. Strip says: \(statusText)")
                #endif
                E2E.note("lab \(mode) round \(round): waveformPeak=\(peak) stopToText=\(String(format: "%.1f", result.seconds))s appState=\(app.state.rawValue) status=\"\(statusText)\" text=\"\(result.text)\"")
                XCTAssertNotEqual(app.state, .runningForeground, "\(mode): BetterWisper came to the front")
                waitForButtonState("idle", timeout: 30)
                // A problem stays on the strip until the next tap, and one failure is enough to know.
                if text.isEmpty { break }
            }
        }
    }

    /// While the keyboard turns speech into text by itself, nobody needs a session, and what is about the
    /// session leaves the home page. It is back as soon as the keyboard is not on its own any more.
    func testSessionControlsLeaveWhileTheKeyboardIsOnItsOwn() {
        addTeardownBlock { [app] in
            app.terminate()
            app.launchEnvironment["BW_LAB_MODE"] = ""
            app.launch()
            app.launchEnvironment["BW_LAB_MODE"] = nil
        }
        let picker = app.descendants(matching: .any).matching(identifier: "keep-alive-picker").firstMatch
        let shortcut = app.buttons["action-button-row"].firstMatch
        let note = app.staticTexts["keyboard-on-its-own"].firstMatch

        // Apple's recognizer needs no model of ours, so this way is ready as soon as it is chosen.
        app.terminate()
        app.launchEnvironment["BW_LAB_MODE"] = "sf:zh-CN"
        app.launch()
        showHome()
        XCTAssertTrue(note.waitForExistence(timeout: 5), "Home does not say that the keyboard records by itself")
        XCTAssertFalse(picker.exists, "\"Stay ready for\" is on Home while the keyboard is on its own")
        XCTAssertFalse(shortcut.exists, "The Action Button row is on Home while the keyboard is on its own")
        XCTAssertFalse(app.buttons["Turn on"].exists, "The session can be turned on while the keyboard is on its own")
        XCTAssertTrue(app.buttons["help-row"].firstMatch.exists, "Help left Home with the session")

        // Only recording is not dictation: the app still makes the text, and needs its session.
        for mode in ["record", ""] {
            app.terminate()
            app.launchEnvironment["BW_LAB_MODE"] = mode
            app.launch()
            showHome()
            XCTAssertTrue(picker.waitForExistence(timeout: 5), "\"Stay ready for\" did not come back with the experiment at \"\(mode)\"")
            XCTAssertTrue(shortcut.exists, "The Action Button row did not come back with the experiment at \"\(mode)\"")
            XCTAssertFalse(note.exists, "Home still says the keyboard records by itself with the experiment at \"\(mode)\"")
        }
    }
}
