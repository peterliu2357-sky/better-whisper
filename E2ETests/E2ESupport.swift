import XCTest

/// Shared plumbing for the end-to-end tests: the apps involved, how sound gets in, and evidence on failure.
enum E2E {
    static let app = XCUIApplication(bundleIdentifier: "com.peterliu.wisper")
    static let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    static let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    static let reminders = XCUIApplication(bundleIdentifier: "com.apple.reminders")
    static let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")

    static let environment = ProcessInfo.processInfo.environment
    /// Host folder for hierarchy dumps and for talking to `scripts/e2e.sh`.
    static let directory = environment["BW_E2E_DIR"] ?? NSTemporaryDirectory()
    /// "file": the app replaces microphone samples with a recording. "mic": the Mac speaks into the simulator's microphone.
    static let audioMode = environment["BW_E2E_AUDIO"] ?? "file"
    static let audioFile = environment["BW_E2E_AUDIO_FILE"] ?? ""
    /// The recording is 4.2 s of speech. Its sentence: 我今天有一个 meeting，要 review 一下这个 feature。
    static let speechSeconds: TimeInterval = 4.2

    static func dump(_ name: String, _ target: XCUIApplication) {
        try? target.debugDescription.write(toFile: "\(directory)/dump-\(name).txt", atomically: true, encoding: .utf8)
    }

    /// Asks the Mac to say the test sentence out loud. Returns once it has finished speaking.
    static func speakOnHost() {
        let request = "\(directory)/speak-request"
        FileManager.default.createFile(atPath: request, contents: nil)
        let deadline = Date().addingTimeInterval(20)
        while FileManager.default.fileExists(atPath: request), Date() < deadline { usleep(100_000) }
    }

    /// Sends a signal to the app's process from the Mac, to freeze, resume or kill it.
    static func signalApp(_ signal: String) {
        let request = "\(directory)/signal-request"
        try? signal.write(toFile: request, atomically: true, encoding: .utf8)
        let deadline = Date().addingTimeInterval(10)
        while FileManager.default.fileExists(atPath: request), Date() < deadline { usleep(50_000) }
    }

    /// The shared event log both the app and the keyboard write, copied next to the dumps by the script.
    static func note(_ text: String) {
        let line = "\(Date()) \(text)\n"
        let path = "\(directory)/test-notes.log"
        if let handle = FileHandle(forWritingAtPath: path) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            handle.closeFile()
        } else {
            FileManager.default.createFile(atPath: path, contents: Data(line.utf8))
        }
    }
}

extension XCUIElement {
    /// Scrolls the given container until the element can be tapped, then taps it.
    func scrollToAndTap(in container: XCUIElement, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        var swipes = 0
        // Lists build their rows lazily, so a row further down does not exist until it is scrolled to.
        while !(waitForExistence(timeout: swipes == 0 ? timeout : 1) && isHittable), swipes < 10 {
            container.swipeUp(velocity: .slow)
            swipes += 1
        }
        XCTAssertTrue(exists && isHittable, "\(self) never appeared", file: file, line: line)
        tap()
    }

    var stringValue: String { (value as? String) ?? "" }
}

extension String {
    var containsChinese: Bool {
        unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
    }
}
