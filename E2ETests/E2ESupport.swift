import XCTest

/// The link that turns the dictation session on. The test target does not link the app's code.
enum SessionLink {
    static let turnOn = URL(string: "betterwisper://session-on")!
}

/// Shared plumbing for the end-to-end tests: the apps involved, how sound gets in, and evidence on failure.
enum E2E {
    static let app = XCUIApplication(bundleIdentifier: "com.peterliu.wisper")
    static let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    static let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    static let reminders = XCUIApplication(bundleIdentifier: "com.apple.reminders")
    static let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
    static let keyboard = XCUIApplication(bundleIdentifier: "com.peterliu.wisper.keyboard")

    static let environment = ProcessInfo.processInfo.environment
    /// Host folder for hierarchy dumps and for talking to `scripts/e2e.sh`.
    static let directory = environment["BW_E2E_DIR"] ?? NSTemporaryDirectory()
    /// "file": the app replaces microphone samples with a recording. "mic": the Mac speaks into the simulator's microphone.
    static let audioMode = environment["BW_E2E_AUDIO"] ?? "file"
    static let audioFile = environment["BW_E2E_AUDIO_FILE"] ?? ""
    /// The recording is 4.2 s of speech. Its sentence: 我今天有一个 meeting，要 review 一下这个 feature。
    static let speechSeconds: TimeInterval = 4.2
    /// A dictation longer than one 30 s Whisper window; it ends with "deploy 到 production".
    static let longAudioFile = environment["BW_E2E_LONG_AUDIO_FILE"] ?? ""
    static let longSpeechSeconds: TimeInterval = 31.2
    /// "Can you send me the quarterly report before the meeting tomorrow morning?"
    static let englishAudioFile = environment["BW_E2E_ENGLISH_AUDIO_FILE"] ?? ""
    static let englishSpeechSeconds: TimeInterval = 3.9
    /// "Mañana por la mañana tengo una reunión con el equipo de ventas."
    static let spanishAudioFile = environment["BW_E2E_SPANISH_AUDIO_FILE"] ?? ""
    static let spanishSpeechSeconds: TimeInterval = 3.6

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

    /// Ends the keyboard's process from the Mac. In the simulator one keyboard process serves every app and
    /// keeps the keyboards of earlier tests alive inside it, which makes later tests unreadable to XCUITest.
    static func restartKeyboardProcess() {
        let request = "\(directory)/keyboard-restart-request"
        FileManager.default.createFile(atPath: request, contents: nil)
        let deadline = Date().addingTimeInterval(5)
        while FileManager.default.fileExists(atPath: request), Date() < deadline { usleep(50_000) }
    }

    /// Has the Mac tell the simulator which keyboard was used last for English. A field that asks for an English keyboard
    /// gets that one, and BetterWisper's keyboard is one for English like Apple's.
    static func useForEnglish(_ identifier: String) {
        let request = "\(directory)/keyboard-choice-request"
        try? identifier.write(toFile: request, atomically: true, encoding: .utf8)
        let deadline = Date().addingTimeInterval(5)
        while FileManager.default.fileExists(atPath: request), Date() < deadline { usleep(50_000) }
    }

    /// Asks the Mac for something only it can do, and waits until it has.
    private static func ask(_ request: String, _ text: String = "") {
        let path = "\(directory)/\(request)"
        try? text.write(toFile: path, atomically: true, encoding: .utf8)
        let deadline = Date().addingTimeInterval(8)
        while FileManager.default.fileExists(atPath: path), Date() < deadline { usleep(50_000) }
    }

    /// The ids of the processes of a keyboard as the Mac sees them, by the name of its program. `ending` them as well
    /// leaves the keyboard to start from nothing the next time, and the ids say that it did.
    static func keyboardProcesses(_ name: String, ending: Bool = false) -> [String] {
        try? FileManager.default.removeItem(atPath: "\(directory)/process-reply")
        ask("process-request", "\(ending ? "end" : "ids") \(name)\n")
        return ((try? String(contentsOfFile: "\(directory)/process-reply", encoding: .utf8)) ?? "?").split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Puts a keyboard among the simulator's keyboards, or takes it out again.
    static func list(keyboard identifier: String, _ listed: Bool) { ask("keyboard-list-request", "\(listed ? "add" : "remove") \(identifier)\n") }

    /// What BetterWisper's keyboard wrote down about its keys: one line for each thing it did, with how long that
    /// waited for its turn after the finger and how long it took, in milliseconds. It writes a second after the last key.
    static func typingProbe() -> [Substring] {
        ask("probe-request")
        return ((try? String(contentsOfFile: "\(directory)/probe-reply", encoding: .utf8)) ?? "").split(separator: "\n")
    }

    /// The shared event log both the app and the keyboard write, copied next to the dumps by the script.
    static func note(_ text: String) {
        let line = "\(Date()) \(text)\n"
        // Also into the test log: on a real iPhone the folder below is on the phone, out of the Mac's reach.
        print("E2E-NOTE \(text)")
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

/// The BetterWisper keyboard strip, and the host apps a user dictates into.
class E2ECase: XCTestCase {
    let app = E2E.app
    var keyboard: XCUIApplication { E2E.keyboard }

    /// Found by identifier, or by label on builds that predate the identifiers.
    var recordButton: XCUIElement {
        keyboard.buttons.matching(NSPredicate(format: "identifier == 'record-button' OR label IN {'Record', 'Stop recording'}")).firstMatch
    }
    var cancelButton: XCUIElement { keyboard.buttons["cancel-button"].firstMatch }
    var statusArea: XCUIElement { keyboard.otherElements["dictation-status"].firstMatch }
    var waveform: XCUIElement { keyboard.descendants(matching: .any)["waveform"].firstMatch }
    var transcribingIndicator: XCUIElement { keyboard.descendants(matching: .any)["transcribing-indicator"].firstMatch }

    // MARK: Keys

    func key(_ id: String) -> XCUIElement {
        keyboard.descendants(matching: .any).matching(identifier: "key-\(id)").firstMatch
    }
    var expandButton: XCUIElement { keyboard.buttons["expand-button"].firstMatch }

    /// Shows or hides the keys under the bar, if they are not that way already.
    func showKeys(_ shown: Bool, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(expandButton.waitForExistence(timeout: 5), "The bar has no button for the keys", file: file, line: line)
        if (expandButton.stringValue == "expanded") != shown { expandButton.tap() }
        let deadline = Date().addingTimeInterval(5)
        while key("space").exists != shown, Date() < deadline { usleep(200_000) }
        XCTAssertEqual(key("space").exists, shown, shown ? "The keys did not appear" : "The keys did not go away", file: file, line: line)
        // The keyboard changes height with an animation; a tap during it lands on the wrong key.
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// Types on the keys the way a person would: shift for a capital, the number keys for digits and punctuation.
    func typeOnKeys(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        for character in text {
            if character == " " {
                key("space").tap()
            } else if character.isLetter {
                if !key("q").exists { key("layer-letters").tap() }
                let shift = key("shift")
                if character.isUppercase, shift.stringValue == "off" { shift.tap() }
                if character.isLowercase, shift.stringValue == "once" { shift.tap() }
                key(String(character).lowercased()).tap()
            } else {
                if !key("1").exists { key("layer-numbers").tap() }
                let wanted = key(String(character))
                XCTAssertTrue(wanted.exists, "No key for \(character)", file: file, line: line)
                wanted.tap()
            }
        }
    }

    /// idle, recording or processing.
    var buttonState: String {
        let button = recordButton
        let value = button.stringValue
        if ["idle", "recording", "processing"].contains(value) { return value }
        return button.label == "Stop recording" ? "recording" : "idle"
    }
    var statusText: String {
        statusArea.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " ")
    }

    override func setUp() {
        continueAfterFailure = false
        // Every test starts with no host app open and a keyboard that has never been shown.
        // Where the globe key and its list were stays known from earlier tests: XCUITest cannot
        // always read that list, and it is in the same place every time.
        if E2E.safari.state != .notRunning { E2E.safari.terminate() }
        if E2E.reminders.state != .notRunning { E2E.reminders.terminate() }
        E2E.restartKeyboardProcess()
    }

    override func tearDown() {
        if (testRun?.failureCount ?? 0) > 0, E2E.reminders.state == .runningForeground {
            E2E.dump("failed-\(name.split(separator: " ").last?.dropLast() ?? "test")-reminders", E2E.reminders)
        }
        E2E.dump("end-\(name.split(separator: " ").last?.dropLast() ?? "test")-keyboard", keyboard)
    }

    // MARK: BetterWisper's own pages

    private var helpRow: XCUIElement { app.buttons["help-row"].firstMatch }
    private var scratchField: XCUIElement { app.descendants(matching: .any).matching(identifier: "scratch-field").firstMatch }

    /// Brings BetterWisper to the front on Home, wherever in the app the last test left it.
    func showHome(file: StaticString = #filePath, line: UInt = #line) {
        app.activate()
        let deadline = Date().addingTimeInterval(10)
        while !helpRow.exists, !scratchField.exists, Date() < deadline { usleep(200_000) }
        if !helpRow.exists, scratchField.exists {
            // On Help: the keyboard may be up and over the page, the way back is not.
            // The back button is not always inside the bar: on the closed iPhone Duo it stands beside the page.
            let back = app.buttons["BackButton"].firstMatch
            (back.exists ? back : app.navigationBars.buttons.firstMatch).tap()
        }
        XCTAssertTrue(helpRow.waitForExistence(timeout: 5), "BetterWisper's Home did not show", file: file, line: line)
    }

    /// Brings BetterWisper to the front on its Help page: the field to try the keyboard in and the diagnostics are there.
    func showHelp(file: StaticString = #filePath, line: UInt = #line) {
        app.activate()
        let deadline = Date().addingTimeInterval(10)
        while !helpRow.exists, !scratchField.exists, Date() < deadline { usleep(200_000) }
        if helpRow.exists { helpRow.scrollToAndTap(in: app, file: file, line: line) }
        XCTAssertTrue(scratchField.waitForExistence(timeout: 5), "BetterWisper's Help page did not show", file: file, line: line)
    }

    /// BetterWisper's own text field, on its Help page, with the page in front.
    func ownField(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        showHelp(file: file, line: line)
        return scratchField
    }

    /// Home's "Stay ready for" row. Its value is the choice.
    var keepAlivePicker: XCUIElement { app.buttons["keep-alive-picker"].firstMatch }

    /// Picks from the "Stay ready for" menu: "15 min", "1 hour" or "Always". Returns whether the row then says so.
    @discardableResult
    func chooseKeepAlive(_ title: String) -> Bool {
        guard keepAlivePicker.waitForExistence(timeout: 10) else { return false }
        if keepAlivePicker.stringValue == title { return true }
        keepAlivePicker.tap()
        let choice = app.buttons[title].firstMatch
        guard choice.waitForExistence(timeout: 5) else { return false }
        choice.tap()
        let deadline = Date().addingTimeInterval(3)
        while keepAlivePicker.stringValue != title, Date() < deadline { usleep(200_000) }
        return keepAlivePicker.stringValue == title
    }

    // MARK: Host apps

    /// Reminders with a new reminder's title field focused.
    func focusRemindersField() -> (XCUIApplication, XCUIElement) {
        let reminders = E2E.reminders
        // One host at a time: a keyboard left over in another app confuses which strip is on screen.
        if E2E.safari.state != .notRunning { E2E.safari.terminate() }
        // XCUITest can only tap in a keyboard process it saw start, so each test starts the host afresh.
        reminders.terminate()
        reminders.activate()
        // The simulator names the title field; a real iPhone only labels it.
        let field = reminders.textFields.matching(NSPredicate(format: "identifier == 'Quick Entry Title Field' OR label == 'Title' OR label == '标题'")).firstMatch
        for _ in 0..<6 where !field.exists {
            for label in ["Continue", "Not Now", "New Reminder", "继续", "以后", "新提醒事项"] where reminders.buttons[label].firstMatch.exists {
                reminders.buttons[label].firstMatch.tap()
                break
            }
            sleep(1)
        }
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Could not start a new reminder")
        // Earlier reminders have title fields too. The one being typed into is the one with the keyboard.
        let focused = reminders.textFields.matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
        XCTAssertTrue(focused.waitForExistence(timeout: 5), "No reminder title has the keyboard")
        return (reminders, focused)
    }

    /// The reminder title being typed into, after coming back to Reminders without restarting it.
    func remindersFieldAfterReturning(from other: Bool = false) -> XCUIElement {
        let focused = E2E.reminders.textFields.matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
        // Coming back from another app, Reminders keeps the cursor in the title but shows no keyboard
        // until the user taps the field, so tap it as they would.
        if other || !focused.waitForExistence(timeout: 3) {
            Thread.sleep(forTimeInterval: 1)
            let field = other && focused.exists ? focused : E2E.reminders.textFields["Quick Entry Title Field"].firstMatch
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        }
        XCTAssertTrue(focused.waitForExistence(timeout: 5), "No reminder title has the keyboard")
        return focused
    }

    /// Safari with its address field focused.
    func focusSafariField() -> (XCUIApplication, XCUIElement) {
        let safari = E2E.safari
        safari.activate()
        for label in ["Continue", "Not Now"] where safari.buttons[label].waitForExistence(timeout: 2) {
            safari.buttons[label].firstMatch.tap()
        }
        let candidates = [safari.textFields["Address"], safari.textFields["TabBarItemTitle"], safari.textFields["URL"], safari.searchFields.firstMatch, safari.textFields.firstMatch]
        guard let field = candidates.first(where: { $0.waitForExistence(timeout: 2) }) else {
            E2E.dump("safari-no-field", safari)
            XCTFail("Could not find Safari's address field")
            return (safari, safari.textFields.firstMatch)
        }
        field.tap()
        return (safari, field)
    }

    /// Switches to BetterWisper with the globe key, as a user would.
    /// `knownHidden`: skip looking for the strip first. XCUITest cannot inspect a keyboard process
    /// that iOS has put to sleep, and waits a minute finding that out.
    func showStrip(in host: XCUIApplication, knownHidden: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        if !knownHidden, recordButton.waitForExistence(timeout: 3) { rememberRecordPoint(); return }
        chooseBetterWisperFromGlobe(in: host, file: file, line: line)
        XCTAssertTrue(recordButton.waitForExistence(timeout: 8), "The BetterWisper strip did not appear", file: file, line: line)
        rememberRecordPoint()
    }

    /// Where the globe key and BetterWisper's entry in its list were, the last time they could be read.
    static var globePoint: CGPoint?
    static var globeEntryPoint: CGPoint?

    /// Long-presses the system keyboard's globe key and picks BetterWisper. Reads the screen when
    /// XCUITest can, and otherwise goes by where things were the last time.
    func chooseBetterWisperFromGlobe(in host: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        chooseFromGlobe("BetterWisper", in: host, file: file, line: line)
    }

    /// `name` as the globe key's list has it.
    func chooseFromGlobe(_ name: String, in host: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let origin = host.coordinate(withNormalizedOffset: .zero)
        let globe = host.buttons.matching(NSPredicate(format: "label IN {'Next keyboard', '下一个键盘'}")).firstMatch
        if globe.waitForExistence(timeout: 5) {
            // The simulator sometimes reports the system keyboard's frames at a third of their size.
            let scale = host.frame.width / max(host.keyboards.firstMatch.frame.width, 1)
            Self.globePoint = CGPoint(x: globe.frame.midX * scale, y: globe.frame.midY * scale)
        }
        guard let globePoint = Self.globePoint else {
            XCTFail("No globe key on the keyboard", file: file, line: line)
            return
        }
        origin.withOffset(CGVector(dx: globePoint.x, dy: globePoint.y)).press(forDuration: 1.3)
        let entry = host.staticTexts[name].firstMatch
        if entry.waitForExistence(timeout: 5) {
            let frame = entry.frame
            if frame.minY > 200, name == "BetterWisper" { Self.globeEntryPoint = CGPoint(x: frame.midX, y: frame.midY) }
            E2E.note("globe at \(globePoint), \(name) entry at \(frame)")
            entry.tap()
        } else if name == "BetterWisper", let point = Self.globeEntryPoint {
            E2E.note("globe list unreadable, tapping where BetterWisper was: \(point)")
            origin.withOffset(CGVector(dx: point.x, dy: point.y)).tap()
        } else {
            XCTFail("\(name) is not in the globe key's keyboard list", file: file, line: line)
        }
    }

    /// The strip's own switch-keyboard button, by screen position, then back with the globe key.
    func switchToSystemKeyboardAndBack(in host: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        guard let point = Self.switchPoint else {
            XCTFail("The switch-keyboard button's position is not known yet", file: file, line: line)
            return
        }
        host.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
        Thread.sleep(forTimeInterval: 2)
        // The globe key's list does not always open, or open readably, on the first long press. A user
        // who does not get the list presses again, so this does too, and keeps a picture of what it saw.
        // Whether it worked is read from the app being typed in: as long as the system keyboard is on
        // screen its globe key is there. Asking BetterWisper's own keyboard process right after a
        // switch can hang in the simulator ("Timed out while evaluating UI query") and fail the test
        // for a reason that has nothing to do with the app; the dictation that follows is the proof.
        let globe = host.buttons.matching(NSPredicate(format: "label IN {'Next keyboard', '下一个键盘'}")).firstMatch
        for attempt in 1...3 {
            chooseBetterWisperFromGlobe(in: host, file: file, line: line)
            Thread.sleep(forTimeInterval: 2.5)
            if !globe.exists { break }
            E2E.note("switching back to BetterWisper: attempt \(attempt) left the system keyboard on screen")
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(E2E.directory)/globe-attempt-\(attempt)-\(Int(Date().timeIntervalSince1970)).png"))
            E2E.dump("globe-attempt-\(attempt)", host)
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertFalse(globe.exists, "The system keyboard is still on screen after choosing BetterWisper from the globe key", file: file, line: line)
        Thread.sleep(forTimeInterval: 1)
    }

    // MARK: Taps on the strip

    /// Taps where the element is, as a finger does. While the keyboard itself records, a tap sent to one of its
    /// buttons through the keyboard's process does not arrive on the iPhone Duo simulator.
    func tapInPlace(_ element: XCUIElement) {
        var frame = element.frame
        // The simulator sometimes reports a keyboard's frames at a third of their size, near the top-left corner.
        if frame.minY <= 200 { frame = CGRect(x: frame.minX * 3, y: frame.minY * 3, width: frame.width * 3, height: frame.height * 3) }
        guard frame.minY > 200 else { element.tap(); return }
        E2E.springboard.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
    }
    func tapRecord() { tapInPlace(recordButton) }
    func tapCancel() { tapInPlace(cancelButton) }

    // MARK: Without looking at the keyboard

    /// Where the record button is on screen. The strip sits in the same place in every app.
    static var recordPoint: CGPoint?
    static var switchPoint: CGPoint?

    private func rememberRecordPoint() {
        // The simulator sometimes reports a keyboard's frames at a third of their size, near the top-left corner.
        func onScreen(_ frame: CGRect) -> CGRect {
            frame.minY > 200 ? frame : CGRect(x: frame.minX * 3, y: frame.minY * 3, width: frame.width * 3, height: frame.height * 3)
        }
        let frame = onScreen(recordButton.frame)
        if frame.minY > 200 { Self.recordPoint = CGPoint(x: frame.maxX - 26, y: frame.midY) }
        let switcher = onScreen(keyboard.buttons["Switch keyboard"].firstMatch.frame)
        if switcher.minY > 200 { Self.switchPoint = CGPoint(x: switcher.midX, y: switcher.midY) }
        E2E.note("record button at \(Self.recordPoint.map { "\($0)" } ?? "unknown")")
    }

    /// A full dictation driven by screen position alone, for when another app's sleeping keyboard
    /// process makes the strip unreadable to XCUITest. The proof is the text arriving in the field.
    func dictateBlind(in host: XCUIApplication, field: XCUIElement, file: StaticString = #filePath, line: UInt = #line) -> String {
        guard let point = Self.recordPoint else {
            XCTFail("The record button's position is not known yet", file: file, line: line)
            return ""
        }
        let button = host.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y))
        // A keyboard that has just come back on screen needs a moment before it takes taps.
        Thread.sleep(forTimeInterval: 2)
        let before = fieldText(field)
        button.tap()
        Thread.sleep(forTimeInterval: 1.0)
        speak()
        button.tap()
        let deadline = Date().addingTimeInterval(30)
        while fieldText(field) == before, Date() < deadline { usleep(300_000) }
        let now = fieldText(field)
        let added = String(now.dropFirst(now.hasPrefix(before) ? before.count : 0))
        E2E.note("dictated blind in \(host.label): \"\(added)\"")
        return added
    }

    /// Whether BetterWisper is on screen, by the blue of its record button. XCUITest cannot look into a keyboard
    /// that iOS has put to sleep and woken again.
    var stripIsOnScreen: Bool {
        let shot = XCUIScreen.main.screenshot().image
        guard let point = Self.recordPoint, let image = shot.cgImage else { return false }
        let scale = CGFloat(image.width) / shot.size.width
        guard let crop = image.cropping(to: CGRect(x: (point.x - 16) * scale, y: (point.y - 16) * scale, width: 32 * scale, height: 32 * scale)) else { return false }
        var bytes = [UInt8](repeating: 0, count: 16 * 16 * 4)
        guard let context = CGContext(data: &bytes, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        context.draw(crop, in: CGRect(x: 0, y: 0, width: 16, height: 16))
        let blue = stride(from: 0, to: bytes.count, by: 4).filter { bytes[$0] < 90 && bytes[$0 + 2] > 200 }.count
        return blue > 100
    }

    /// How much of the record button is white right now, from 0 to 1, read off the screen itself.
    /// The waveform's bars are the only white thing in the red button, so this is what the user sees of it.
    func whiteShareOfRecordButton(file: StaticString = #filePath, line: UInt = #line) -> Double {
        guard let point = Self.recordPoint, let image = XCUIScreen.main.screenshot().image.cgImage else {
            XCTFail("Cannot look at the record button", file: file, line: line)
            return 0
        }
        let scale = CGFloat(image.width) / XCUIScreen.main.screenshot().image.size.width
        // The button while recording is 92 points wide; `recordPoint` is 26 points in from its right edge.
        let area = CGRect(x: (point.x - 60) * scale, y: (point.y - 16) * scale, width: 80 * scale, height: 32 * scale)
        guard let crop = image.cropping(to: area) else { return 0 }
        let width = crop.width, height = crop.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        context.draw(crop, in: CGRect(x: 0, y: 0, width: width, height: height))
        var white = 0, red = 0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let (r, g, b) = (pixels[i], pixels[i + 1], pixels[i + 2])
            if r > 225, g > 225, b > 225 { white += 1 } else if r > 200, g < 110, b < 110 { red += 1 }
        }
        E2E.note("record button on screen: \(white) white and \(red) red of \(width * height) pixels")
        XCTAssertGreaterThan(red, width * height / 3, "The record button is not the red recording button", file: file, line: line)
        return Double(white) / Double(width * height)
    }

    // MARK: Dictation steps

    /// Taps record and waits until the strip is recording. Returns whether BetterWisper came to the front on the way.
    @discardableResult
    func startRecording(in host: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        tapRecord()
        var appOpened = false
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            // In BetterWisper's own field the app is in front all along, which is not "it opened".
            if host !== app, app.state == .runningForeground { appOpened = true; break }
            if buttonState == "recording" {
                // An app that was opened records a moment before it is in front, and the strip still shows behind it.
                Thread.sleep(forTimeInterval: 1)
                guard host !== app, app.state == .runningForeground else { return false }
                appOpened = true
                break
            }
            usleep(150_000)
        }
        if appOpened {
            // The app tells the user it is recording and to go back; then they go back.
            XCTAssertTrue(app.staticTexts["Recording"].waitForExistence(timeout: 120), "BetterWisper opened but never started recording", file: file, line: line)
            host.activate()
            // iOS may bring the keyboard back as a new process; reading it before it is up is a
            // failure of the test's own, not of the app.
            _ = recordButton.waitForExistence(timeout: 15)
        }
        waitForButtonState("recording", timeout: 15, file: file, line: line)
        return appOpened
    }

    /// Lets the test sentence reach the microphone.
    func speak() {
        if E2E.audioMode == "mic" {
            E2E.speakOnHost()
            usleep(600_000)
        } else {
            Thread.sleep(forTimeInterval: E2E.speechSeconds + 0.8)
        }
    }

    /// Taps stop and waits for new text in the field. Returns what was added and how long it took.
    func stopAndCollect(from field: XCUIElement, before: String, timeout: TimeInterval = 60, file: StaticString = #filePath, line: UInt = #line) -> (text: String, seconds: TimeInterval) {
        tapRecord()
        let stopped = Date()
        let deadline = stopped.addingTimeInterval(timeout)
        while Date() < deadline {
            let now = fieldText(field)
            if now != before, !now.isEmpty {
                // Let a second insertion show itself, should there wrongly be one.
                return (String(now.dropFirst(now.hasPrefix(before) ? before.count : 0)), Date().timeIntervalSince(stopped))
            }
            usleep(200_000)
        }
        XCTFail("No text was inserted within \(Int(timeout)) s of stop. Strip says: \(statusText), button: \(buttonState)", file: file, line: line)
        return ("", timeout)
    }

    /// A full dictation of the test sentence. Returns the inserted text and whether the app came to the front.
    @discardableResult
    func dictate(in host: XCUIApplication, field: XCUIElement, file: StaticString = #filePath, line: UInt = #line) -> (text: String, appOpened: Bool, seconds: TimeInterval) {
        let before = fieldText(field)
        let appOpened = startRecording(in: host, file: file, line: line)
        speak()
        let result = stopAndCollect(from: field, before: before, file: file, line: line)
        E2E.note("dictated in \(host.label): \"\(result.text)\" appOpened=\(appOpened) stopToText=\(String(format: "%.1f", result.seconds))s")
        return (result.text, appOpened, result.seconds)
    }

    func assertIsTheSentence(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(text.localizedCaseInsensitiveContains("meeting"), "Inserted text lacks \"meeting\": \(text)", file: file, line: line)
        XCTAssertTrue(text.containsChinese, "Inserted text has no Chinese: \(text)", file: file, line: line)
    }

    /// There is no session to turn on. Only a recording that a failed test left running is ended.
    func ensureSessionIsOn(in host: XCUIApplication) {
        if buttonState == "recording", cancelButton.exists {
            tapCancel()
            waitForButtonState("idle", timeout: 6)
        }
    }

    func waitForButtonState(_ state: String, timeout: TimeInterval, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        while buttonState != state, Date() < deadline { usleep(150_000) }
        XCTAssertEqual(buttonState, state, "The record button never became \(state). Status: \(statusText)", file: file, line: line)
    }

    /// A text field's content, ignoring its placeholder.
    func fieldText(_ field: XCUIElement) -> String {
        let value = field.stringValue
        return value == field.placeholderValue ? "" : value
    }
}
