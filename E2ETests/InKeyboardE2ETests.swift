import XCTest

/// The keyboard records through a hidden web page and transcribes by itself.
final class InKeyboardE2ETests: E2ECase {
    /// The keyboard records and transcribes by itself: BetterWisper is not running, and does not come to the front.
    func testKeyboardDictatesWhileTheAppIsNotRunning() {
        app.terminate()
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        for round in 1...3 {
            let result = dictate(in: reminders, field: field)
            assertIsTheSentence(result.text)
            XCTAssertFalse(result.appOpened, "Dictation \(round) brought BetterWisper to the front")
            XCTAssertEqual(app.state, .notRunning, "Dictation \(round) started BetterWisper")
        }
    }

    /// There is no session any more: nothing on Home turns one on, keeps one, or puts one on the Action Button.
    func testHomeHasNoSession() {
        showHome()
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "keep-alive-picker").firstMatch.exists, "\"Stay ready for\" is on Home")
        XCTAssertFalse(app.buttons["action-button-row"].firstMatch.exists, "The Action Button row is on Home")
        XCTAssertFalse(app.buttons["Turn on"].exists || app.buttons["Turn off"].exists, "A session can be turned on or off on Home")
        let status = app.descendants(matching: .any).matching(identifier: "session-status").firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        let deadline = Date().addingTimeInterval(120)
        while !status.label.hasPrefix("Ready"), Date() < deadline { sleep(1) }
        XCTAssertTrue(status.label.hasPrefix("Ready"), "Home does not say the keyboard is ready: \(status.label)")
    }
}
