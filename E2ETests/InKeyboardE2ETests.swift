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
            guard app.buttons["Turn on"].waitForExistence(timeout: 10) || app.buttons["Turn off"].exists else {
                throw XCTSkip("BetterWisper is not set up on this iPhone yet")
            }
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
                recordButton.tap()
                let stopped = Date()
                var text = ""
                // Until there is text, or the strip is idle again and says why there is none.
                while Date().timeIntervalSince(stopped) < 240 {
                    let now = fieldText(field)
                    if now != before, !now.isEmpty { text = String(now.dropFirst(now.hasPrefix(before) ? before.count : 0)); break }
                    if Date().timeIntervalSince(stopped) > 2, buttonState == "idle" { break }
                    usleep(200_000)
                }
                let result = (text: text, seconds: Date().timeIntervalSince(stopped))
                XCTAssertFalse(text.isEmpty, "\(mode) round \(round): no text. Strip says: \(statusText)")
                E2E.note("lab \(mode) round \(round): waveformPeak=\(peak) stopToText=\(String(format: "%.1f", result.seconds))s appState=\(app.state.rawValue) status=\"\(statusText)\" text=\"\(result.text)\"")
                XCTAssertNotEqual(app.state, .runningForeground, "\(mode): BetterWisper came to the front")
                waitForButtonState("idle", timeout: 30)
                // A problem stays on the strip until the next tap, and one failure is enough to know.
                if text.isEmpty { break }
            }
        }
    }
}
