import XCTest

/// Not a test of anything: takes the pictures of Home and Help that go into docs/screenshots.
/// Skipped unless `scripts/screenshots.sh` asks for it, which also sets the simulator up for it.
final class ScreenshotE2ETests: E2ECase {
    private static let directory = E2E.environment["BW_E2E_SHOTS"] ?? ""

    // No host app and no keyboard are needed for these.
    override func setUp() { continueAfterFailure = false }
    override func tearDown() {}

    func testPictures() throws {
        try XCTSkipIf(Self.directory.isEmpty, "Only for scripts/screenshots.sh")
        app.terminate()
        app.launchEnvironment["BW_TEST_AUDIO_FILE"] = E2E.audioFile
        app.launch()
        let record = app.buttons["Record"].firstMatch, stop = app.buttons["Stop"].firstMatch
        // Greyed out until the speech model is loaded.
        let ready = Date().addingTimeInterval(120)
        while !(record.exists && record.isEnabled), Date() < ready { usleep(500_000) }
        XCTAssertTrue(record.isEnabled, "The speech model did not load")
        XCTAssertFalse(app.staticTexts["last-text"].exists, "The script was to remove the last dictation first")
        shoot("home-off")

        record.tap()
        XCTAssertTrue(stop.waitForExistence(timeout: 15), "Recording did not start")
        Thread.sleep(forTimeInterval: 2.8)
        shoot("recording")
        Thread.sleep(forTimeInterval: E2E.speechSeconds - 2.3)
        stop.tap()
        XCTAssertTrue(app.staticTexts["last-text"].waitForExistence(timeout: 60), "The dictation gave no text")
        Thread.sleep(forTimeInterval: 1)
        shoot("home-last-dictation")

        showHelp()
        Thread.sleep(forTimeInterval: 1)
        shoot("help")
        showHome()
        app.buttons["Turn off"].firstMatch.tap()
    }

    /// Every screen the device has: on an iPhone Duo only one of them is lit, and which one depends on how it is held.
    private func shoot(_ name: String) {
        for (index, screen) in XCUIScreen.screens.enumerated() {
            let path = "\(Self.directory)/\(name)-screen\(index).png"
            FileManager.default.createFile(atPath: path, contents: screen.screenshot().pngRepresentation)
        }
    }
}
