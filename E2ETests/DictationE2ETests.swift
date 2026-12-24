import XCTest

/// What a new user does, driven through the real UI: set the app up, then dictate into other apps.
/// Run with `scripts/e2e.sh`, which starts from a fresh install.
final class DictationE2ETests: E2ECase {
    // Tests run in alphabetical order and the first one sets the app up as a new user does,
    // so nothing may sort before testFreshUser….

    // Tests run in alphabetical order. The first one sets the app up; the rest rely on that.

    /// Behavior 1: a new user gets through setup and dictates their first words into another app.
    func testFreshUserSetsUpAndDictatesFirstWords() throws {
        try setUpAsNewUser()
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        XCTAssertEqual(buttonState, "idle")

        let first = dictate(in: reminders, field: field)
        assertIsTheSentence(first.text)
        XCTAssertTrue(first.appOpened, "The very first dictation has to open BetterWisper to turn the microphone on")
    }

    /// Once the session is on, dictation keeps working without the app ever coming to the front again.
    func testKeyboardKeepsWorkingAcrossDictationsAndApps() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)

        for round in 1...3 {
            let result = dictate(in: reminders, field: field)
            assertIsTheSentence(result.text)
            XCTAssertFalse(result.appOpened, "Dictation \(round) threw the user out to BetterWisper although the session was on")
        }

        let (safari, address) = focusSafariField()
        showStrip(in: safari)
        let inSafari = dictate(in: safari, field: address)
        assertIsTheSentence(inSafari.text)
        XCTAssertFalse(inSafari.appOpened, "Dictating in a second app threw the user out to BetterWisper")

        Thread.sleep(forTimeInterval: 60)
        let afterIdle = dictate(in: safari, field: address)
        assertIsTheSentence(afterIdle.text)
        XCTAssertFalse(afterIdle.appOpened, "After a minute idle the record tap threw the user out to BetterWisper")
    }

    /// Stopping at once, stopping twice and cancelling all leave the keyboard usable and never silent.
    func testKeyboardNeverFailsSilently() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)
        let before = fieldText(field)

        // Record then stop at once: nothing to transcribe, and the strip has to say so.
        recordButton.tap()
        recordButton.tap()
        waitForButtonState("idle", timeout: 20)
        let reason = statusText
        E2E.note("instant stop -> \"\(reason)\"")
        XCTAssertFalse(reason.isEmpty || reason == "Tap to dictate", "An empty recording ended without telling the user why")
        XCTAssertEqual(fieldText(field), before, "An empty recording inserted text")

        // Cancel throws the recording away.
        startRecording(in: reminders)
        speak()
        cancelButton.tap()
        waitForButtonState("idle", timeout: 6)
        Thread.sleep(forTimeInterval: 4)
        XCTAssertEqual(fieldText(field), before, "A cancelled recording inserted text")
        XCTAssertTrue(statusText.contains("Tap to dictate"), "After cancel the strip says: \(statusText)")

        // Stop tapped twice quickly: one transcription, one insertion.
        startRecording(in: reminders)
        speak()
        recordButton.tap()
        recordButton.tap()
        waitForButtonState("idle", timeout: 60)
        Thread.sleep(forTimeInterval: 3)
        let added = String(fieldText(field).dropFirst(before.count))
        assertIsTheSentence(added)
        XCTAssertEqual(added.lowercased().components(separatedBy: "meeting").count - 1, 1, "A double tap on stop inserted the text more than once: \(added)")

        // And the keyboard still works.
        assertIsTheSentence(dictate(in: reminders, field: field).text)
    }

    /// What happened on the phone: the app stops answering, or is gone, while the keyboard is up.
    func testKeyboardRecoversWhenAppIsFrozenOrKilled() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)

        // (a) The app is frozen for 3 s when record is tapped. It is slow, not dead: the user must stay where they are.
        E2E.signalApp("STOP")
        recordButton.tap()
        Thread.sleep(forTimeInterval: 3)
        E2E.signalApp("CONT")
        waitForButtonState("recording", timeout: 10)
        XCTAssertNotEqual(app.state, .runningForeground, "A 3 s stall made the keyboard throw the user out to BetterWisper")

        // (b) A stop sent while the app is frozen is honored when it wakes.
        let before = fieldText(field)
        speak()
        E2E.signalApp("STOP")
        recordButton.tap()
        Thread.sleep(forTimeInterval: 3)
        E2E.signalApp("CONT")
        let deadline = Date().addingTimeInterval(60)
        while fieldText(field) == before, Date() < deadline { usleep(300_000) }
        assertIsTheSentence(String(fieldText(field).dropFirst(before.count)))

        // A 10 s freeze during a recording: afterwards the keyboard still gets the user to a result or a clear message.
        startRecording(in: reminders)
        speak()
        E2E.signalApp("STOP")
        recordButton.tap()
        Thread.sleep(forTimeInterval: 10)
        E2E.signalApp("CONT")
        Thread.sleep(forTimeInterval: 3)
        E2E.note("after 10 s freeze: button=\(buttonState) status=\"\(statusText)\"")
        if buttonState == "recording" { recordButton.tap() }
        waitForButtonState("idle", timeout: 60)

        // (c) The app is killed. The next tap opens it and dictation works again.
        E2E.signalApp("KILL")
        Thread.sleep(forTimeInterval: 2)
        let revived = dictate(in: reminders, field: field)
        assertIsTheSentence(revived.text)
        XCTAssertTrue(revived.appOpened, "With the app gone, record has to open it")
        XCTAssertFalse(dictate(in: reminders, field: field).appOpened, "After recovery the next dictation opened the app again")
    }

    /// The user finishes the sentence, thinks for half a minute, then taps stop. Silence must not turn into words.
    func testLongSilenceAfterSpeechAddsNothing() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)
        let before = fieldText(field)

        startRecording(in: reminders)
        speak()
        Thread.sleep(forTimeInterval: 35)
        let result = stopAndCollect(from: field, before: before)
        E2E.note("after 35 s of silence: \"\(result.text)\" stopToText=\(String(format: "%.1f", result.seconds))s")
        assertIsTheSentence(result.text)
        let afterSentence = result.text.components(separatedBy: "feature").last ?? ""
        let extra = afterSentence.trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.whitespacesAndNewlines))
        XCTAssertTrue(extra.isEmpty, "Silence after the sentence became text: \(result.text)")
    }

    /// Behavior 3: one button, three states. idle → recording → processing → idle.
    func testRecordButtonCyclesThroughThreeStates() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)
        let before = fieldText(field)
        XCTAssertEqual(buttonState, "idle")
        XCTAssertFalse(cancelButton.exists, "Cancel is showing while idle")

        recordButton.tap()
        waitForButtonState("recording", timeout: 5)
        XCTAssertTrue(waveform.exists, "No waveform while recording")
        XCTAssertTrue(cancelButton.exists, "No cancel button while recording")
        speak()

        recordButton.tap()
        let tapped = Date()
        let stateAfterStop = buttonState
        let readAfter = Date().timeIntervalSince(tapped)
        let indicatorShown = transcribingIndicator.exists
        E2E.note("state read \(String(format: "%.2f", readAfter)) s after stop: \(stateAfterStop), indicator \(indicatorShown)")
        if fieldText(field) == before {
            XCTAssertEqual(stateAfterStop, "processing", "Right after stop the button was \(stateAfterStop), so the user cannot tell that anything is happening")
            XCTAssertTrue(indicatorShown, "No transcribing indicator after stop")
        }
        XCTAssertFalse(cancelButton.exists, "Cancel is still showing after stop")

        waitForButtonState("idle", timeout: 60)
        // The text lands a moment after the button is back.
        let arrives = Date().addingTimeInterval(5)
        while fieldText(field) == before, Date() < arrives { usleep(200_000) }
        assertIsTheSentence(String(fieldText(field).dropFirst(before.count)))

        // Error path: record, stop at once. Back to idle with a visible reason and nothing inserted.
        let settled = fieldText(field)
        recordButton.tap()
        recordButton.tap()
        waitForButtonState("idle", timeout: 20)
        XCTAssertFalse(statusText.isEmpty || statusText == "Tap to dictate", "An empty recording gave no reason")
        XCTAssertEqual(fieldText(field), settled, "An empty recording inserted text")
    }

    /// A second app right after the first: the text has to land in the app the user is in.
    func testSecondAppGetsItsOwnText() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)
        assertIsTheSentence(dictate(in: reminders, field: field).text)
        let inReminders = fieldText(field)

        let (safari, address) = focusSafariField()
        assertIsTheSentence(dictateBlind(in: safari, field: address))
        assertIsTheSentence(dictateBlind(in: safari, field: address))

        reminders.activate()
        XCTAssertEqual(fieldText(remindersFieldAfterReturning(from: true)), inReminders, "Text dictated in the second app also landed in the first")
    }

    /// A field that takes the letters of English alone has our keyboard, and what is dictated there is inserted.
    /// (Its name comes after that of the fresh user's test, which has to run first on a new install.)
    func testLettersOfEnglishAloneFieldTakesADictation() {
        // The test before this one leaves the app scrolled down to its own field, where "Recording" is not on screen.
        app.terminate()
        let (reminders, _) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)
        let host = XCUIApplication(bundleIdentifier: "com.peterliu.wisper.e2e.field")
        host.launchEnvironment = ["FIELD_KEYBOARD": "the last one", "FIELD_TYPE": "1"]
        host.launch()
        defer { host.terminate() }
        let field = host.textViews["keyboard-field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "The test field did not open")
        assertIsTheSentence(dictateBlind(in: host, field: field))
    }

    /// App A, then app B, then back to A, which was never closed.
    func testReturningToTheFirstAppStillInsertsText() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)
        assertIsTheSentence(dictate(in: reminders, field: field).text)

        let (safari, address) = focusSafariField()
        assertIsTheSentence(dictateBlind(in: safari, field: address))

        reminders.activate()
        // In the simulator Reminders mostly comes back with the cursor in the field and no keyboard, whichever keyboard
        // it is that does not come from Apple: one that only draws a word does the same (docs/evidence/return-to-first-app.md).
        // A field the cursor was not in brings it up, so go to the notes and back. On a real iPhone it comes back by
        // itself (checked by hand on 2026-12-06).
        // The title is not tapped before that: it would bring up the edit menu, which covers the notes.
        XCTAssertTrue(reminders.wait(for: .runningForeground, timeout: 10))
        Thread.sleep(forTimeInterval: 3)
        E2E.note("back in the first app, the keyboard is \(stripIsOnScreen ? "on screen" : "not on screen")")
        if !stripIsOnScreen {
            let notes = reminders.descendants(matching: .any).matching(NSPredicate(format: "identifier CONTAINS[c] 'Notes' OR label == 'Notes' OR placeholderValue == 'Notes'")).firstMatch
            XCTAssertTrue(notes.waitForExistence(timeout: 5), "The reminder has no notes field")
            // Its left end: the empty field does not take the cursor from a tap in its middle.
            notes.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.5)).tap()
            Thread.sleep(forTimeInterval: 2)
            XCTAssertTrue(stripIsOnScreen, "Another field did not bring the keyboard back either")
            _ = remindersFieldAfterReturning(from: true)
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertTrue(stripIsOnScreen, "BetterWisper is not on screen in the first app")
        let again = remindersFieldAfterReturning(), before = fieldText(again)
        assertIsTheSentence(dictateBlind(in: reminders, field: again))
        // The tap can have put the cursor inside the first sentence, so count instead of looking at the end.
        func sentences(_ text: String) -> Int { text.lowercased().components(separatedBy: "meeting").count - 1 }
        XCTAssertEqual(sentences(fieldText(again)), sentences(before) + 1, "Not inserted exactly once: \(fieldText(again))")
    }

    /// After dictating in another app, the field inside BetterWisper itself works too.
    func testOwnAppFieldAfterAnotherApp() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)
        assertIsTheSentence(dictate(in: reminders, field: field).text)

        // The field is on the Help page.
        let own = ownField()
        own.scrollToAndTap(in: app)
        Thread.sleep(forTimeInterval: 1.5)
        assertIsTheSentence(dictateBlind(in: app, field: own))
        assertIsTheSentence(dictateBlind(in: app, field: own))
    }

    /// The user leaves for the Home Screen and comes back to the same field.
    func testReshownKeyboardStillInsertsText() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)
        assertIsTheSentence(dictate(in: reminders, field: field).text)

        // Leave for the Home Screen and come back.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
        reminders.activate()
        assertIsTheSentence(dictateBlind(in: reminders, field: remindersFieldAfterReturning()))
    }

    /// The keyboard's last stop belongs to the dictation it ended. It must not end a recording that is
    /// started in the app later, after the app was closed and opened again.
    func testRecordingInTheAppIsNotCutByAnOldStop() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)
        assertIsTheSentence(dictate(in: reminders, field: field).text)

        app.terminate()
        app.launch()
        let record = app.buttons["Record"].firstMatch
        // Record is greyed out until the speech model is loaded.
        let ready = Date().addingTimeInterval(90)
        while !(record.exists && record.isEnabled), Date() < ready {
            if !record.exists { app.swipeUp(velocity: .slow) }
            usleep(500_000)
        }
        record.scrollToAndTap(in: app, timeout: 15)
        let stop = app.buttons["Stop"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 15), "Recording did not start")
        Thread.sleep(forTimeInterval: E2E.speechSeconds + 0.5)
        XCTAssertTrue(stop.exists, "The recording ended by itself before Stop was tapped")
        stop.tap()
        let result = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'meeting'")).firstMatch
        var swipes = 0
        while !result.waitForExistence(timeout: swipes == 0 ? 20 : 2), swipes < 6 {
            app.swipeUp(velocity: .slow)
            swipes += 1
        }
        XCTAssertTrue(result.exists, "The words recorded in the app did not come out")
    }

    /// While recording, the bar shows that it listens, not a guess at the words: the guesses were
    /// often wrong and made the bar stutter. The words come once, when the recording is stopped.
    func testNoWordsAreShownWhileRecording() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)

        let before = fieldText(field)
        startRecording(in: reminders)
        var seen: Set<String> = []
        let deadline = Date().addingTimeInterval(E2E.speechSeconds + 5)
        while Date() < deadline {
            seen.insert(statusText)
            usleep(250_000)
        }
        E2E.note("the bar while recording said: \(seen.sorted())")
        XCTAssertEqual(buttonState, "recording", "The recording ended by itself")
        for text in seen {
            XCTAssertFalse(text.localizedCaseInsensitiveContains("meeting") || text.containsChinese, "The bar showed words while recording: \(text)")
        }
        XCTAssertTrue(seen.contains { $0.contains("Listening") }, "The bar never said it was listening: \(seen.sorted())")

        let result = stopAndCollect(from: field, before: before)
        E2E.note("no preview: stopToText=\(String(format: "%.1f", result.seconds))s")
        assertIsTheSentence(result.text)
    }

    /// The last dictation can be copied from the app with one tap, also after the app was closed:
    /// the way to get the words back when they did not land where they were meant to.
    func testLastDictationCanBeCopied() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)
        let dictated = dictate(in: reminders, field: field).text
        assertIsTheSentence(dictated)

        app.terminate()
        app.launch()
        let last = app.staticTexts["last-text"].firstMatch
        let copy = app.buttons["copy-last-button"].firstMatch
        copy.scrollToAndTap(in: app, timeout: 15)
        XCTAssertEqual(last.label, dictated, "Home does not show the last dictation")
        XCTAssertEqual(copy.label, "Copied", "The button does not confirm the copy")

        // What was copied is what a paste gives.
        let own = ownField()
        own.scrollToAndTap(in: app)
        Thread.sleep(forTimeInterval: 1)
        own.press(forDuration: 1.3)
        let paste = app.menuItems["Paste"].firstMatch
        XCTAssertTrue(paste.waitForExistence(timeout: 5), "No Paste in the field's menu")
        paste.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(fieldText(own), dictated, "Pasting did not give the last dictation")
    }

    /// Dictating in the app itself: when it is done the text and its Copy button are where the user is looking.
    func testTryItShowsItsResultWhereTheUserIsLooking() {
        // From a fresh start: the session is off, so starting and ending the recording change the most rows.
        app.terminate()
        app.launch()
        let record = app.buttons["Record"].firstMatch
        // Record is greyed out until the speech model is loaded.
        let ready = Date().addingTimeInterval(90)
        while !(record.exists && record.isEnabled), Date() < ready {
            if !record.exists { app.swipeUp(velocity: .slow) }
            usleep(500_000)
        }
        // To the end of the list, so that all of Try it is on screen before the recording starts.
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        record.scrollToAndTap(in: app, timeout: 15)
        let stop = app.buttons["Stop"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 15), "Recording did not start")
        Thread.sleep(forTimeInterval: E2E.speechSeconds + 0.5)
        stop.tap()
        let last = app.staticTexts["last-text"].firstMatch
        let copy = app.buttons["copy-last-button"].firstMatch
        let deadline = Date().addingTimeInterval(30)
        while !(last.exists && copy.exists && copy.isEnabled), Date() < deadline { usleep(300_000) }
        XCTAssertTrue(last.exists && last.isHittable, "After a dictation in the app, its text is not on screen")
        XCTAssertTrue(copy.exists && copy.isHittable, "After a dictation in the app, Copy is not on screen")
        assertIsTheSentence(last.label)
    }

    /// What was dictated in the app's own Try it stays in the app: a keyboard that comes up in another
    /// app afterwards did not ask for it and must not type it.
    func testTryItResultIsNotTypedByAKeyboardLater() {
        app.terminate()
        app.launch()
        let record = app.buttons["Record"].firstMatch
        let ready = Date().addingTimeInterval(90)
        while !(record.exists && record.isEnabled), Date() < ready {
            if !record.exists { app.swipeUp(velocity: .slow) }
            usleep(500_000)
        }
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        record.scrollToAndTap(in: app, timeout: 15)
        let stop = app.buttons["Stop"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 15), "Recording did not start")
        Thread.sleep(forTimeInterval: E2E.speechSeconds + 0.5)
        stop.tap()
        let last = app.staticTexts["last-text"].firstMatch
        let deadline = Date().addingTimeInterval(30)
        while !last.exists, Date() < deadline { usleep(300_000) }
        XCTAssertTrue(last.exists, "The dictation in the app gave no text")
        assertIsTheSentence(last.label)

        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        Thread.sleep(forTimeInterval: 4)
        let typed = fieldText(field)
        E2E.note("after a dictation in the app, the field in Reminders holds: \"\(typed)\"")
        XCTAssertEqual(typed, "", "The keyboard typed what was dictated in the app's Try it")
    }

    /// A dictation longer than the 30 s Whisper hears at a time arrives whole, last words included.
    func testLongDictationKeepsItsLastWords() throws {
        try XCTSkipIf(E2E.audioMode != "file", "Needs the recorded long dictation")
        app.terminate()
        app.launchEnvironment["BW_TEST_AUDIO_FILE"] = E2E.longAudioFile
        app.launch()
        addTeardownBlock { [app] in
            // The next tests hear the short sentence again.
            app.terminate()
            app.launchEnvironment["BW_TEST_AUDIO_FILE"] = E2E.audioFile
            app.launch()
            _ = app.wait(for: .runningForeground, timeout: 10)
        }

        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        let before = fieldText(field)
        startRecording(in: reminders)
        Thread.sleep(forTimeInterval: E2E.longSpeechSeconds + 0.8)
        let result = stopAndCollect(from: field, before: before, timeout: 120)
        E2E.note("long dictation: \"\(result.text)\" stopToText=\(String(format: "%.1f", result.seconds))s")
        assertIsTheSentence(result.text)
        XCTAssertTrue(result.text.localizedCaseInsensitiveContains("production"), "The last words of a \(Int(E2E.longSpeechSeconds)) s dictation are missing: \(result.text)")
    }

    /// BetterWisper is for any language, with nothing to choose: Home offers no language setting.
    func testHomeHasNoLanguageChoice() {
        showHome()
        XCTAssertTrue(keepAlivePicker.waitForExistence(timeout: 10), "Home is not showing")
        // Home, and Help, which took over what Home had further down.
        for page in ["Home", "Help"] {
            if page == "Help" { showHelp() }
            for _ in 0..<4 {
                XCTAssertFalse(app.staticTexts["Language"].exists, "\(page) still has a Language section")
                XCTAssertFalse(app.buttons["中文 + English"].exists || app.buttons["Auto detect"].exists || app.buttons["English only"].exists, "\(page) still offers language modes")
                app.swipeUp(velocity: .slow)
            }
        }
    }

    /// A sentence in another language than Chinese or English arrives in that language.
    func testSpanishDictationArrivesInSpanish() throws {
        try XCTSkipIf(E2E.audioMode != "file", "Needs the recorded Spanish sentence")
        app.terminate()
        app.launchEnvironment["BW_TEST_AUDIO_FILE"] = E2E.spanishAudioFile
        app.launch()
        addTeardownBlock { [app] in
            // The next tests hear the mixed sentence again.
            app.terminate()
            app.launchEnvironment["BW_TEST_AUDIO_FILE"] = E2E.audioFile
            app.launch()
            _ = app.wait(for: .runningForeground, timeout: 10)
        }

        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        let before = fieldText(field)
        startRecording(in: reminders)
        Thread.sleep(forTimeInterval: E2E.spanishSpeechSeconds + 0.8)
        let result = stopAndCollect(from: field, before: before, timeout: 60)
        E2E.note("Spanish dictation: \"\(result.text)\" stopToText=\(String(format: "%.1f", result.seconds))s")
        XCTAssertTrue(result.text.localizedCaseInsensitiveContains("reuni"), "The Spanish sentence did not arrive: \"\(result.text)\"")
        XCTAssertFalse(result.text.containsChinese, "Spanish arrived as Chinese: \(result.text)")
    }

    /// The default language mode takes Chinese, English, or both in one sentence.
    /// A sentence that is all English arrives as English.
    func testPureEnglishInTheDefaultLanguageMode() throws {
        try XCTSkipIf(E2E.audioMode != "file", "Needs the recorded English sentence")
        app.terminate()
        app.launchEnvironment["BW_TEST_AUDIO_FILE"] = E2E.englishAudioFile
        app.launch()
        addTeardownBlock { [app] in
            // The next tests hear the mixed sentence again.
            app.terminate()
            app.launchEnvironment["BW_TEST_AUDIO_FILE"] = E2E.audioFile
            app.launch()
            _ = app.wait(for: .runningForeground, timeout: 10)
        }

        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        let before = fieldText(field)
        startRecording(in: reminders)
        Thread.sleep(forTimeInterval: E2E.englishSpeechSeconds + 0.8)
        let result = stopAndCollect(from: field, before: before, timeout: 60)
        E2E.note("English dictation: \"\(result.text)\" stopToText=\(String(format: "%.1f", result.seconds))s")
        XCTAssertTrue(result.text.localizedCaseInsensitiveContains("quarterly report"), "The English sentence did not arrive: \"\(result.text)\"")
        XCTAssertFalse(result.text.containsChinese, "English arrived as Chinese: \(result.text)")
    }

    /// After an update the model takes a while to load. The user can dictate meanwhile: the strip says
    /// that the model is loading, and the words arrive when it is ready.
    func testModelStillLoadingDoesNotLoseADictation() {
        app.terminate()
        app.launchEnvironment["BW_TEST_MODEL_DELAY"] = "25"
        app.launch()
        addTeardownBlock { [app] in app.launchEnvironment["BW_TEST_MODEL_DELAY"] = nil }

        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        let before = fieldText(field)
        startRecording(in: reminders)
        XCTAssertTrue(statusText.localizedCaseInsensitiveContains("model"), "While recording, the strip does not say the speech model is still loading: \(statusText)")
        speak()
        recordButton.tap()
        Thread.sleep(forTimeInterval: 2)
        let waiting = statusText + " " + transcribingIndicator.label
        XCTAssertTrue(waiting.localizedCaseInsensitiveContains("loading"), "After stop, the strip does not say it is waiting for the speech model: \(waiting)")
        XCTAssertEqual(fieldText(field), before, "Text arrived before the model could have been ready")

        let deadline = Date().addingTimeInterval(60)
        while fieldText(field) == before, Date() < deadline { usleep(300_000) }
        assertIsTheSentence(String(fieldText(field).dropFirst(before.count)))
        waitForButtonState("idle", timeout: 6)
        XCTAssertFalse(statusText.localizedCaseInsensitiveContains("loading"), "The strip still talks about loading after the model is ready: \(statusText)")
    }

    /// A wrong word can be fixed without leaving the dictation keyboard.
    func testKeyboardDeleteKeyRemovesCharacters() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)
        assertIsTheSentence(dictate(in: reminders, field: field).text)
        let full = fieldText(field)

        let delete = keyboard.descendants(matching: .any).matching(identifier: "delete-button").firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 3), "No delete key on the strip")
        for _ in 1...3 { delete.tap() }
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(fieldText(field), String(full.dropLast(3)), "Three taps on delete did not remove exactly three characters")

        delete.press(forDuration: 2)
        Thread.sleep(forTimeInterval: 0.5)
        let afterHold = fieldText(field)
        XCTAssertTrue(full.hasPrefix(afterHold), "Holding delete changed text it should not have: \(afterHold)")
        XCTAssertLessThan(afterHold.count, full.count - 3 - 8, "Holding delete for two seconds removed only \(full.count - 3 - afterHold.count) characters")

        delete.press(forDuration: 6)
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(fieldText(field), "", "Holding delete did not empty the field")
        delete.tap()
        delete.tap()
        XCTAssertEqual(fieldText(field), "")
        XCTAssertEqual(buttonState, "idle", "The strip did not survive deleting in an empty field")

        // And dictation still works afterwards.
        assertIsTheSentence(dictate(in: reminders, field: field).text)
    }

    /// Most apps put "send" or "search" on the keyboard's return key, so the strip has one,
    /// and it does what the field asks: here, Safari's address field goes to the page.
    func testReturnKeySubmitsWhatWasDictated() {
        let (reminders, _) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)

        let (safari, address) = focusSafariField()
        assertIsTheSentence(dictateBlind(in: safari, field: address))
        let key = keyboard.buttons["return-button"].firstMatch
        if key.waitForExistence(timeout: 3) {
            XCTAssertTrue(["go", "search"].contains(key.stringValue), "In Safari's address field the return key says: \(key.stringValue)")
            key.tap()
        } else {
            // A second app's strip is not always readable: the return key sits left of the record button.
            guard let point = Self.recordPoint else { return XCTFail("The record button's position is not known") }
            safari.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x - 56, dy: point.y)).tap()
        }
        // Submitting leaves the address field: the page (or its error page) takes over and the keyboard goes away.
        let focused = safari.textFields.matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
        let deadline = Date().addingTimeInterval(10)
        while focused.exists, Date() < deadline { usleep(300_000) }
        XCTAssertFalse(focused.exists, "After the return key the address field still has the keyboard: nothing was submitted")
    }

    /// The message fields of some chat apps ask for a send key that is off while the field is empty,
    /// and never tell the keyboard that their text changed. After a dictation there the send key
    /// stayed grey, and the message could not be sent without leaving the field and coming back.
    func testReturnKeyWakesUpInAFieldThatTellsNothing() {
        addTeardownBlock { [self] in
            if expandButton.exists, expandButton.stringValue == "expanded" { expandButton.tap() }
            app.terminate()
            app.launchEnvironment["BW_TEST_QUIET_FIELD"] = nil
            app.launch()
            _ = app.wait(for: .runningForeground, timeout: 10)
        }
        app.terminate()
        app.launchEnvironment["BW_TEST_QUIET_FIELD"] = "1"
        app.launch()
        // The session is turned on here, so that no record tap has to relaunch the app without the field.
        let turnOn = app.buttons["Turn on"].firstMatch, turnOff = app.buttons["Turn off"].firstMatch
        if !turnOff.waitForExistence(timeout: 5) { turnOn.tap() }
        XCTAssertTrue(turnOff.waitForExistence(timeout: 10), "The session did not turn on")

        // The fields are on the Help page.
        showHelp()
        let quiet = app.descendants(matching: .any).matching(identifier: "quiet-field").firstMatch
        quiet.scrollToAndTap(in: app, timeout: 15)
        showStrip(in: app)
        showKeys(false)
        let send = keyboard.buttons["return-button"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 5), "No return key on the bar")
        XCTAssertEqual(send.stringValue, "send")
        XCTAssertFalse(send.isEnabled, "The send key is on although the field is empty")

        // A dictation arrives: the message can be sent at once.
        assertIsTheSentence(dictate(in: app, field: quiet).text)
        let awake = Date().addingTimeInterval(2)
        while !send.isEnabled, Date() < awake { usleep(100_000) }
        XCTAssertTrue(send.isEnabled, "The send key is still off after a dictation was typed into the field")
        send.tap()
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertEqual(fieldText(quiet), "", "The send key did not send")
        // Whether the key is on now is not asserted: such a field does not say that it is empty again,
        // and a send key that is on over an empty field does no harm.

        // The same on the keys. Coming back to the field is when it says that it is empty.
        let own = app.descendants(matching: .any).matching(identifier: "scratch-field").firstMatch
        own.tap()
        quiet.tap()
        showKeys(true)
        let keySend = key("return")
        let asleep = Date().addingTimeInterval(3)
        while keySend.isEnabled, Date() < asleep { usleep(100_000) }
        XCTAssertFalse(keySend.isEnabled, "The keys' send key is on although the field is empty")
        key("h").tap()
        let typed = Date().addingTimeInterval(2)
        while !keySend.isEnabled, Date() < typed { usleep(100_000) }
        XCTAssertTrue(keySend.isEnabled, "The keys' send key is still off after a letter was typed")
    }

    /// In a field of several lines the return key starts a new line, and says so.
    func testReturnKeyStartsANewLine() {
        // Whatever the session is doing, Help has the field to try the keyboard in.
        let own = ownField()
        own.scrollToAndTap(in: app, timeout: 15)
        showStrip(in: app)
        ensureSessionIsOn(in: app)
        assertIsTheSentence(dictate(in: app, field: own).text)
        let before = fieldText(own)

        let key = keyboard.buttons["return-button"].firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 3), "No return key on the strip")
        XCTAssertEqual(key.stringValue, "return")
        key.tap()
        Thread.sleep(forTimeInterval: 0.6)
        // The field can hold text from earlier tests with the cursor in the middle of it:
        // the new line goes where the cursor is, right after what was just dictated.
        let after = fieldText(own)
        let lines = { (text: String) in text.filter { $0 == "\n" }.count }
        XCTAssertEqual(after.count, before.count + 1, "The return key did not add exactly one character: \(after)")
        XCTAssertEqual(lines(after), lines(before) + 1, "The return key did not start a new line: \(after)")

        // While recording, delete and return make room for cancel and the waveform.
        startRecording(in: app)
        XCTAssertFalse(key.exists, "The return key is still there while recording")
        cancelButton.tap()
        waitForButtonState("idle", timeout: 6)
    }

    /// The session stays on for as long as the user chose, counted from the last dictation,
    /// and Home says when it will end. In this test a minute lasts two seconds.
    func testSessionStaysOnForTheChosenTime() {
        app.terminate()
        app.launchEnvironment["BW_TEST_MINUTE_SECONDS"] = "2"
        app.launch()
        // A teardown block and not `defer`: a failed assertion ends the test without running `defer`.
        addTeardownBlock { [self] in
            // Later tests get real minutes and the setting a new user has.
            app.terminate()
            app.launchEnvironment["BW_TEST_MINUTE_SECONDS"] = nil
            app.launch()
            var isBack = false
            for _ in 0..<3 where !isBack { isBack = chooseKeepAlive("1 hour") }
            E2E.note("keep-alive back to 1 hour: \(isBack)")
        }
        let turnOn = app.buttons["Turn on"].firstMatch, turnOff = app.buttons["Turn off"].firstMatch
        let end = app.staticTexts["session-end"].firstMatch
        XCTAssertTrue(turnOn.waitForExistence(timeout: 10), "Home did not show a session that is off")
        XCTAssertEqual(keepAlivePicker.stringValue, "1 hour", "A new user's session does not stay on for 1 hour")

        // 15 "minutes": on at first, off once they have passed.
        // Said here, so that a session that later stays on is not blamed for a choice that was never made.
        XCTAssertTrue(chooseKeepAlive("15 min"), "15 min was tapped and is not chosen")
        turnOn.tap()
        XCTAssertTrue(turnOff.waitForExistence(timeout: 10), "The session did not turn on")
        XCTAssertTrue(end.waitForExistence(timeout: 3), "Home does not say when the session ends")
        XCTAssertTrue(end.label.localizedCaseInsensitiveContains("turns off at"), "Unexpected: \(end.label)")
        Thread.sleep(forTimeInterval: 8)
        XCTAssertTrue(turnOff.exists, "The session ended after 4 of its 15 minutes")

        // A dictation starts the count again.
        let record = app.buttons["Record"].firstMatch
        record.scrollToAndTap(in: app)
        let stop = app.buttons["Stop"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 5), "Recording did not start")
        Thread.sleep(forTimeInterval: E2E.speechSeconds + 0.5)
        stop.tap()
        // The list stays where it is: Record is back under the finger, not scrolled away.
        XCTAssertTrue(record.waitForExistence(timeout: 30), "The dictation did not finish, or the list jumped away from it")
        XCTAssertTrue(record.isHittable, "The list jumped away from Try it when the dictation ended")
        let dictated = Date()
        app.swipeDown()
        // By now more than 15 minutes have passed since the session was turned on, but not since the dictation.
        Thread.sleep(forTimeInterval: 20)
        XCTAssertTrue(turnOff.exists, "The session ended 10 minutes after a dictation although it is set to 15")
        let deadline = dictated.addingTimeInterval(40)
        while !turnOn.exists, Date() < deadline { usleep(300_000) }
        XCTAssertTrue(turnOn.exists, "The session was still on 20 minutes after the last dictation")
        XCTAssertFalse(end.exists, "Home still says when the session ends although it is off")

        // Until turned off: still on long after 15 minutes would have ended it.
        XCTAssertTrue(chooseKeepAlive("Always"), "Always was tapped and is not chosen")
        turnOn.tap()
        XCTAssertTrue(turnOff.waitForExistence(timeout: 10), "The session did not turn on")
        XCTAssertTrue(end.waitForExistence(timeout: 3) && end.label.localizedCaseInsensitiveContains("until you turn it off"), "Home does not say the session stays on")
        Thread.sleep(forTimeInterval: 45)
        XCTAssertTrue(turnOff.exists, "The session ended although it is set to stay on until turned off")
        turnOff.tap()
        XCTAssertTrue(turnOn.waitForExistence(timeout: 5), "Turn off did not end the session")
    }

    /// One step turns the session on from outside the app: the shortcut for the Action Button,
    /// Back Tap or Siri, and the link it shares with a Shortcuts "Open URL" action.
    func testSessionTurnsOnFromAShortcut() {
        app.terminate()
        app.launch()
        let turnOn = app.buttons["Turn on"].firstMatch, turnOff = app.buttons["Turn off"].firstMatch
        if turnOff.waitForExistence(timeout: 5) { turnOff.tap() }
        XCTAssertTrue(turnOn.waitForExistence(timeout: 10), "The session is not off to begin with")
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1)

        XCUIDevice.shared.system.open(SessionLink.turnOn)
        let open = E2E.springboard.buttons["Open"].firstMatch
        if open.waitForExistence(timeout: 3) { open.tap() }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "The link did not open BetterWisper")
        XCTAssertTrue(turnOff.waitForExistence(timeout: 10), "The session is not on after the shortcut's link")

        // With the session on, the keyboard records without opening the app.
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        let before = fieldText(field)
        XCTAssertFalse(startRecording(in: reminders), "The record tap opened BetterWisper although the shortcut had turned the session on")
        speak()
        assertIsTheSentence(stopAndCollect(from: field, before: before).text)
    }

    /// On an iPhone the microphone can refuse a tap for a moment, while iOS is reconfiguring audio, and
    /// says so with an exception. That took the app down. It must turn the session on a moment later
    /// instead, and when the microphone stays unready, say so and stay up.
    func testMicrophoneNotReadyDoesNotCrashTheApp() {
        addTeardownBlock { [app] in
            app.terminate()
            app.launchEnvironment["BW_TEST_TAP_FAULTS"] = nil
            app.launch()
            _ = app.wait(for: .runningForeground, timeout: 10)
        }
        let turnOn = app.buttons["Turn on"].firstMatch, turnOff = app.buttons["Turn off"].firstMatch

        // Not ready once: the user notices nothing.
        app.terminate()
        app.launchEnvironment["BW_TEST_TAP_FAULTS"] = "1"
        app.launch()
        XCTAssertTrue(turnOn.waitForExistence(timeout: 10), "The session is not off after a launch")
        turnOn.tap()
        XCTAssertTrue(turnOff.waitForExistence(timeout: 10), "The session did not turn on after the microphone was not ready once")
        XCTAssertEqual(app.state, .runningForeground, "BetterWisper is gone after the microphone was not ready once")

        // Never ready: an error the user can read, and the app is still there.
        app.terminate()
        app.launchEnvironment["BW_TEST_TAP_FAULTS"] = "1000"
        app.launch()
        XCTAssertTrue(turnOn.waitForExistence(timeout: 10), "The session is not off after a launch")
        turnOn.tap()
        let message = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'microphone was not ready'")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 15), "No message says that the microphone was not ready")
        XCTAssertEqual(app.state, .runningForeground, "BetterWisper is gone after the microphone stayed unready")
        XCTAssertTrue(turnOn.exists, "The session shows as on although the microphone never started")
    }

    /// On an iPhone the microphone engine can refuse to start with a Core Audio error (-10868) while
    /// another app is playing audio. The user saw that raw error and the session stayed off. A moment
    /// later the engine usually starts, so the session must turn on by itself; when it never starts,
    /// the message must be a sentence a person can act on, without error codes.
    func testMicrophoneThatCannotStartIsRetriedAndExplained() {
        addTeardownBlock { [app] in
            app.terminate()
            app.launchEnvironment["BW_TEST_START_FAULTS"] = nil
            app.launch()
            _ = app.wait(for: .runningForeground, timeout: 10)
        }
        let turnOn = app.buttons["Turn on"].firstMatch, turnOff = app.buttons["Turn off"].firstMatch
        let rawError = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'avfaudio' OR label CONTAINS '10868' OR label CONTAINS[c] 'operation couldn'")).firstMatch

        // Refused once: the user notices nothing.
        app.terminate()
        app.launchEnvironment["BW_TEST_START_FAULTS"] = "1"
        app.launch()
        XCTAssertTrue(turnOn.waitForExistence(timeout: 10), "The session is not off after a launch")
        turnOn.tap()
        XCTAssertTrue(turnOff.waitForExistence(timeout: 10), "The session did not turn on after the engine refused to start once")
        XCTAssertFalse(rawError.exists, "A raw error is shown: \(rawError.label)")

        // Refused every time: a sentence that says what to do, and no error code.
        app.terminate()
        app.launchEnvironment["BW_TEST_START_FAULTS"] = "1000"
        app.launch()
        XCTAssertTrue(turnOn.waitForExistence(timeout: 10), "The session is not off after a launch")
        turnOn.tap()
        let message = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'microphone could not start'")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 15), "No message says that the microphone could not start")
        XCTAssertTrue(message.label.localizedCaseInsensitiveContains("another app"), "The message does not say what to do: \(message.label)")
        XCTAssertFalse(rawError.exists, "A raw error is shown: \(rawError.label)")
        XCTAssertTrue(turnOn.exists, "The session shows as on although the microphone never started")
        XCTAssertEqual(app.state, .runningForeground, "BetterWisper is gone after the microphone could not start")
    }

    /// While the session is on, iOS shows it as a Live Activity (Lock Screen, Dynamic Island), and
    /// takes it away when the session is turned off.
    func testSessionShowsAsALiveActivityWhileItIsOn() {
        app.terminate()
        app.launch()
        let turnOn = app.buttons["Turn on"].firstMatch, turnOff = app.buttons["Turn off"].firstMatch
        let status = app.staticTexts["session-status"].firstMatch
        if turnOff.waitForExistence(timeout: 5) { turnOff.tap() }
        XCTAssertTrue(turnOn.waitForExistence(timeout: 10), "The session is not off to begin with")
        XCTAssertEqual(status.stringValue, "", "A Live Activity is shown although the session is off")

        turnOn.tap()
        XCTAssertTrue(turnOff.waitForExistence(timeout: 10), "The session did not turn on")
        let shown = Date().addingTimeInterval(5)
        while status.stringValue.isEmpty, Date() < shown { usleep(200_000) }
        XCTAssertEqual(status.stringValue, "Shown on the Lock Screen", "No Live Activity for the session that is on")

        // What iOS itself shows of it outside the app.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        let outside = E2E.springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'dictation session' OR label CONTAINS[c] 'BetterWisper' OR identifier CONTAINS[c] 'wisper'"))
        E2E.note("live activity outside the app: \(outside.allElementsBoundByIndex.prefix(8).map { "\($0.elementType.rawValue):\($0.identifier):\($0.label)" })")

        app.activate()
        XCTAssertTrue(turnOff.waitForExistence(timeout: 10))
        turnOff.tap()
        XCTAssertTrue(turnOn.waitForExistence(timeout: 10), "The session did not turn off")
        let gone = Date().addingTimeInterval(5)
        while !status.stringValue.isEmpty, Date() < gone { usleep(200_000) }
        XCTAssertEqual(status.stringValue, "", "The Live Activity stayed after the session was turned off")
    }

    /// The keys under the bar: an English keyboard for the words that are quicker typed than said.
    func testKeysTypeASentence() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        addTeardownBlock { [self] in
            // Every other test meets the bar alone.
            if expandButton.exists, expandButton.stringValue == "expanded" { expandButton.tap() }
        }
        let barHeight = keyboard.otherElements["dictation-status"].firstMatch.frame.minY
        showKeys(true)
        E2E.note("bar top without keys \(barHeight), with keys \(statusArea.frame.minY)")
        XCTAssertLessThan(statusArea.frame.minY, barHeight - 100, "The keyboard did not grow for the keys")
        XCTAssertTrue(recordButton.exists && recordButton.isHittable, "With the keys shown, the record button is gone")
        XCTAssertFalse(keyboard.descendants(matching: .any).matching(identifier: "delete-button").firstMatch.exists, "With the keys shown, the bar still has its own delete key")

        // Every key of the letters is on screen and wide enough for a finger.
        let screen = E2E.springboard.frame
        for id in ["q", "p", "a", "l", "shift", "z", "m", "delete", "layer-numbers", "space", "return"] {
            let frame = key(id).frame
            XCTAssertTrue(screen.contains(frame), "Key \(id) is partly off screen: \(frame)")
            XCTAssertGreaterThanOrEqual(frame.width, 26, "Key \(id) is too narrow: \(frame)")
            XCTAssertGreaterThanOrEqual(frame.height, 30, "Key \(id) is too low: \(frame)")
        }
        XCTAssertLessThan(key("q").frame.maxX, key("w").frame.minX + 1, "q and w overlap")

        // A sentence starts with a capital by itself; the rest is lower case.
        XCTAssertEqual(key("shift").stringValue, "once", "An empty field does not start with a capital")
        key("h").tap(); key("i").tap()
        XCTAssertEqual(fieldText(field), "Hi")
        typeOnKeys(" there 42.")
        key("space").tap()
        XCTAssertTrue(key("q").waitForExistence(timeout: 2), "Space after the full stop did not bring the letters back")
        key("o").tap(); key("k").tap()
        XCTAssertEqual(fieldText(field), "Hi there 42. Ok")

        // Shift for one capital, twice for capitals until it is tapped again.
        typeOnKeys(" aB ")
        XCTAssertEqual(fieldText(field), "Hi there 42. Ok aB ")
        key("shift").doubleTap()
        XCTAssertEqual(key("shift").stringValue, "locked", "A double tap on shift did not lock capitals")
        key("u").tap(); key("s").tap(); key("a").tap()
        key("shift").tap()
        XCTAssertEqual(key("shift").stringValue, "off")
        XCTAssertEqual(fieldText(field), "Hi there 42. Ok aB USA")

        // Delete takes one character; two quick spaces end the sentence.
        key("delete").tap()
        Thread.sleep(forTimeInterval: 0.4)
        XCTAssertEqual(fieldText(field), "Hi there 42. Ok aB US")
        key("space").doubleTap()
        Thread.sleep(forTimeInterval: 0.4)
        XCTAssertEqual(fieldText(field), "Hi there 42. Ok aB US. ")
        XCTAssertEqual(key("shift").stringValue, "once", "No capital after the full stop")

        // The other symbols.
        key("layer-numbers").tap()
        key("layer-symbols").tap()
        key("#").tap(); key("+").tap()
        key("layer-letters").tap()
        Thread.sleep(forTimeInterval: 0.4)
        XCTAssertEqual(fieldText(field), "Hi there 42. Ok aB US. #+")

        showKeys(false)
        XCTAssertEqual(statusArea.frame.minY, barHeight, accuracy: 2, "Without the keys the bar is not where it was")
        XCTAssertTrue(keyboard.descendants(matching: .any).matching(identifier: "delete-button").firstMatch.waitForExistence(timeout: 3), "Without the keys the bar's delete key did not come back")
    }

    /// The keys are where and as large as the system keyboard's, so that a thumb finds them where
    /// it is used to. A picture of each keyboard is kept with the evidence.
    func testKeysSitWhereTheSystemKeyboardsDo() {
        let (reminders, _) = focusRemindersField()
        showStrip(in: reminders)
        addTeardownBlock { [self] in
            if expandButton.exists, expandButton.stringValue == "expanded" { expandButton.tap() }
        }
        showKeys(true)
        let ids = ["q", "p", "a", "l", "z", "m", "shift", "delete", "space", "return"]
        let screen = E2E.springboard.frame
        var ours: [String: CGRect] = [:]
        // The simulator sometimes reports a keyboard's frames at a third of their size, near the top-left corner.
        func onScreen(_ frame: CGRect) -> CGRect {
            frame.minY > 200 ? frame : CGRect(x: frame.minX * 3, y: frame.minY * 3, width: frame.width * 3, height: frame.height * 3)
        }
        for id in ids { ours[id] = onScreen(key(id).frame) }
        let switchKey = keyboard.buttons["Switch keyboard"].firstMatch
        XCTAssertTrue(switchKey.exists, "The bar has no switch-keyboard button")
        let switchFrame = onScreen(switchKey.frame)
        let switchPoint = CGPoint(x: switchFrame.midX, y: switchFrame.midY)
        picture("ours")

        reminders.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: switchPoint.x, dy: switchPoint.y)).tap()
        let globe = reminders.buttons.matching(NSPredicate(format: "label IN {'Next keyboard', '下一个键盘'}")).firstMatch
        XCTAssertTrue(globe.waitForExistence(timeout: 8), "The system keyboard did not come up")
        Thread.sleep(forTimeInterval: 1)
        let scale = reminders.frame.width / max(reminders.keyboards.firstMatch.frame.width, 1)
        func system(_ label: String) -> CGRect {
            let element = reminders.keyboards.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@ OR identifier ==[c] %@", label, label)).firstMatch
            let frame = element.exists ? element.frame : .zero
            return CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale)
        }
        var theirs: [String: CGRect] = [:]
        for id in ids { theirs[id] = system(id) }
        picture("system")
        E2E.dump("system-keyboard", reminders)
        for id in ids { E2E.note("key \(id): ours \(ours[id]!) system \(theirs[id]!)") }

        // On this iPhone iOS starts a keyboard's own view a few points in from the screen's edges, and
        // nothing of it is found outside that: the keys at the edges are compared by their inner side.
        let inset = 8.0
        for id in ["q", "p", "a", "l", "z", "m", "shift", "delete", "return"] {
            let (mine, its) = (ours[id]!, theirs[id]!)
            XCTAssertGreaterThan(its.width, 0, "The system keyboard has no \(id) key to compare with")
            XCTAssertEqual(mine.height, its.height, accuracy: 1.5, "Key \(id) is not as high as the system keyboard's")
            XCTAssertEqual(mine.minY, its.minY, accuracy: 2, "Key \(id) is not as far down the screen as the system keyboard's")
            if its.minX < inset {
                XCTAssertEqual(mine.maxX, its.maxX, accuracy: 2, "Key \(id) does not end where the system keyboard's does")
            } else if its.maxX > screen.width - inset {
                XCTAssertEqual(mine.minX, its.minX, accuracy: 2, "Key \(id) does not start where the system keyboard's does")
            } else {
                XCTAssertEqual(mine.width, its.width, accuracy: 1.5, "Key \(id) is not as wide as the system keyboard's")
                XCTAssertEqual(mine.minX, its.minX, accuracy: 2, "Key \(id) is not where the system keyboard has it")
            }
        }
        XCTAssertEqual(ours["a"]!.minY - ours["q"]!.minY, theirs["a"]!.minY - theirs["q"]!.minY, accuracy: 1.5, "The rows are not as far apart as the system keyboard's")
        XCTAssertEqual(ours["z"]!.minY - ours["a"]!.minY, theirs["z"]!.minY - theirs["a"]!.minY, accuracy: 1.5, "The rows are not as far apart as the system keyboard's")

        // Leave BetterWisper's keyboard up, as every other test expects to find it.
        chooseBetterWisperFromGlobe(in: reminders)
        XCTAssertTrue(recordButton.waitForExistence(timeout: 8), "BetterWisper's keyboard did not come back")
    }

    /// Two thumbs at 15 keys a second, each finger going down before the one before it has lifted.
    /// Nothing may be missing, doubled or out of order. The system keyboard is given the same touches.
    func testKeysTypedFastLoseNothing() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        addTeardownBlock { [self] in
            if expandButton.exists, expandButton.stringValue == "expanded" { expandButton.tap() }
        }
        showKeys(true)
        let letters = keyPoints("qwertyuiopasdfghjklzxcvbnm".map(String.init) + ["space", "layer-numbers"])
        let sentence = "the quick brown fox jumps over the lazy dog and all of them run back home again before it rains"
        var expected = "", wrong: [String] = []
        for (index, rate) in [8.0, 12, 15, 20].enumerated() {
            type(sentence + " ", on: letters, perSecond: rate)
            expected += (index == 0 ? "The" : "the") + sentence.dropFirst(3) + " "
            let typed = settledText(field, expecting: expected)
            E2E.note("fast typing at \(rate)/s: \(typed == expected ? "complete" : "WRONG") \(typed.count) of \(expected.count)")
            if typed != expected { wrong.append("\(rate)/s: \(typed)") }
            expected = typed
        }
        XCTAssertEqual(wrong, [], "Text typed fast is not what was typed")
    }

    /// From a digit back to letters by way of the space bar, without a pause: the keys change under the fingers.
    func testKeysTypedFastAcrossLayers() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        addTeardownBlock { [self] in
            if expandButton.exists, expandButton.stringValue == "expanded" { expandButton.tap() }
        }
        showKeys(true)
        var points = keyPoints("qwertyuiopasdfghjklzxcvbnm".map(String.init) + ["space", "layer-numbers"])
        key("layer-numbers").tap()
        XCTAssertTrue(key("5").waitForExistence(timeout: 3))
        points.merge(keyPoints("1234567890".map(String.init))) { old, _ in old }
        key("layer-letters").tap()
        XCTAssertTrue(key("q").waitForExistence(timeout: 3))
        var expected = "", wrong: [String] = []
        for index in 0..<4 {
            play(["m", "e", "e", "t", "space", "a", "t", "space", "layer-numbers", "5", "space", "o", "r", "space", "layer-numbers", "1", "2", "space", "p", "m", "space"], on: points, perSecond: 12)
            expected += (index == 0 ? "M" : "m") + "eet at 5 or 12 pm "
            let typed = settledText(field, expecting: expected)
            E2E.note("layers \(index): \(typed == expected ? "complete" : "WRONG") \"\(typed)\"")
            if typed != expected { wrong.append(typed) }
            expected = typed
        }
        XCTAssertEqual(wrong, [], "Digits and letters typed fast are not what was typed")
    }

    /// Fingers land between keys as often as on them.
    func testKeysTypeWhenTouchedBetween() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        addTeardownBlock { [self] in
            if expandButton.exists, expandButton.stringValue == "expanded" { expandButton.tap() }
        }
        showKeys(true)
        let frames = keyFrames(["q", "w", "a", "g", "h", "b", "space"])
        let spots: [(String, CGPoint)] = [
            ("between q and w", CGPoint(x: frames["q"]!.maxX, y: frames["q"]!.midY)),
            ("between g and h", CGPoint(x: frames["g"]!.maxX, y: frames["g"]!.midY)),
            ("between the first two rows", CGPoint(x: frames["g"]!.midX, y: frames["g"]!.minY - 2)),
            ("between the second and third row", CGPoint(x: frames["b"]!.midX, y: frames["b"]!.minY - 2)),
            ("between the letters and space", CGPoint(x: frames["space"]!.midX, y: frames["space"]!.minY - 2)),
            ("beside a", CGPoint(x: frames["a"]!.minX - 6, y: frames["a"]!.midY)),
        ]
        var length = 0, last = fieldText(field)
        var silent: [String] = []
        for (name, point) in [("on g", CGPoint(x: frames["g"]!.midX, y: frames["g"]!.midY))] + spots {
            FastTouches.playing([FastTouch(point: point, down: 0, up: 0.06)])
            usleep(700_000)
            let text = fieldText(field)
            E2E.note("touch \(name) at \(point): \(text.count - length) character(s), now \"\(text)\"")
            // One character more, unless it was a space that corrected the letters before it: then the text is another.
            if text.count != length + 1, !(text.hasSuffix(" ") && text != last) { silent.append(name) }
            length = text.count
            last = text
        }
        XCTAssertEqual(silent, [], "Touches here typed nothing")

        // The same fingers on the system keyboard, to know what they are worth. It may correct words, so its
        // text is only noted.
        let places = keyPoints("qwertyuiopasdfghjklzxcvbnm".map(String.init) + ["space"])
        let switchFrame = keyboard.buttons["Switch keyboard"].firstMatch.frame
        let shrunk = switchFrame.minY < 200 ? 3.0 : 1
        reminders.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: switchFrame.midX * shrunk, dy: switchFrame.midY * shrunk)).tap()
        let globe = reminders.buttons.matching(NSPredicate(format: "label IN {'Next keyboard', '下一个键盘'}")).firstMatch
        XCTAssertTrue(globe.waitForExistence(timeout: 8), "The system keyboard did not come up")
        chooseFromGlobe("English (US)", in: reminders)
        Thread.sleep(forTimeInterval: 1)
        for (name, point) in spots {
            let before = fieldText(field).count
            FastTouches.playing([FastTouch(point: point, down: 0, up: 0.06)])
            usleep(700_000)
            E2E.note("system keyboard, touch \(name): \(fieldText(field).count - before) character(s)")
        }
        for rate in [12.0, 20] {
            let before = fieldText(field).count
            type(" the quick brown fox jumps over the lazy dog ", on: places, perSecond: rate)
            sleep(1)
            E2E.note("system keyboard at \(rate)/s: \"\(fieldText(field).dropFirst(before))\"")
        }
        chooseBetterWisperFromGlobe(in: reminders)
        XCTAssertTrue(recordButton.waitForExistence(timeout: 8), "BetterWisper's keyboard did not come back")
    }

    /// The middle of keys on the screen.
    private func keyPoints(_ ids: [String]) -> [String: CGPoint] {
        keyFrames(ids).mapValues { CGPoint(x: $0.midX, y: $0.midY) }
    }

    private func keyFrames(_ ids: [String]) -> [String: CGRect] {
        Dictionary(uniqueKeysWithValues: ids.map { id in
            let frame = key(id).frame
            // The simulator sometimes reports a keyboard's frames at a third of their size, near the top-left corner.
            return (id, frame.minY > 200 ? frame : CGRect(x: frame.minX * 3, y: frame.minY * 3, width: frame.width * 3, height: frame.height * 3))
        })
    }

    private func type(_ text: String, on points: [String: CGPoint], perSecond: Double) {
        play(text.map { $0 == " " ? "space" : String($0) }, on: points, perSecond: perSecond)
    }

    /// One finger after the other, without a pause.
    private func play(_ ids: [String], on points: [String: CGPoint], perSecond: Double) {
        let beat = 1 / perSecond
        let touches = ids.enumerated().map { index, id in
            let down = Double(index) * beat
            return FastTouch(point: points[id]!, down: down, up: down + beat * 0.6)
        }
        FastTouches.playing(touches)
    }

    private func settledText(_ field: XCUIElement, expecting expected: String) -> String {
        let deadline = Date().addingTimeInterval(4)
        var text = fieldText(field)
        while text != expected, Date() < deadline { usleep(200_000); text = fieldText(field) }
        return text
    }

    private func picture(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(E2E.directory)/keys-\(name).png"))
    }

    /// Keys or no keys is the user's choice. It holds in the next app, and dictation works either way.
    func testKeysStayAsTheUserLeftThem() {
        let (reminders, _) = focusRemindersField()
        showStrip(in: reminders)
        addTeardownBlock { [self] in
            if expandButton.exists, expandButton.stringValue == "expanded" { expandButton.tap() }
        }
        showKeys(true)

        // Another app, another keyboard process: the keys are there without asking again.
        let own = ownField()
        own.scrollToAndTap(in: app, timeout: 15)
        showStrip(in: app)
        XCTAssertTrue(key("space").waitForExistence(timeout: 5), "In the next app the keys were hidden again")

        // Dictating with the keys shown.
        ensureSessionIsOn(in: app)
        assertIsTheSentence(dictate(in: app, field: own).text)

        // The return key of the keys.
        let before = fieldText(own)
        let lines = { (text: String) in text.filter { $0 == "\n" }.count }
        XCTAssertEqual(key("return").stringValue, "return")
        key("return").tap()
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(lines(fieldText(own)), lines(before) + 1, "The return key of the keys did not start a new line")
        key("x").tap()
        Thread.sleep(forTimeInterval: 0.4)
        XCTAssertEqual(fieldText(own).count, before.count + 2, "A key typed after return did not add exactly one character")

        // Hidden here, hidden there.
        showKeys(false)
        let (again, _) = focusRemindersField()
        showStrip(in: again)
        XCTAssertTrue(expandButton.waitForExistence(timeout: 5))
        XCTAssertEqual(expandButton.stringValue, "collapsed", "Back in the first app the keys were shown again")
        XCTAssertFalse(key("space").exists, "Back in the first app the keys were shown again")
    }

    /// Off by default, and then nothing of what is typed is kept. On, it counts every key typed in any app.
    func testTypingIsRecordedOnlyWhileTheUserWantsIt() {
        // The switch and its button are on the Help page.
        showHelp()
        let record = app.switches["record-typing"].firstMatch, clear = app.buttons["clear-typing"].firstMatch
        func turn(_ on: Bool) {
            // The row is wide; only its switch, at the right end, turns it.
            XCTAssertTrue(record.waitForExistence(timeout: 10))
            let inner = record.switches.firstMatch
            (inner.exists ? inner : record).tap()
            Thread.sleep(forTimeInterval: 0.7)
            // The page stays where it is, with the switch under the finger.
            XCTAssertTrue(record.exists && record.isHittable, "Turning the switch moved it off the screen")
            XCTAssertEqual(record.stringValue, on ? "1" : "0", "The switch did not turn")
            if !on {
                XCTAssertEqual(clear.label, "Clear 0 recorded keys", "Turning it off did not delete the keys")
                XCTAssertFalse(clear.isEnabled)
            }
        }
        func openHome() {
            showHelp()
            for _ in 0..<6 where !(record.exists && record.isHittable && clear.exists && clear.isHittable) { app.swipeUp(velocity: .slow) }
            Thread.sleep(forTimeInterval: 1)
        }
        func type(_ ids: [String]) {
            let (reminders, _) = focusRemindersField()
            showStrip(in: reminders)
            showKeys(true)
            for id in ids { key(id).tap() }
            Thread.sleep(forTimeInterval: 1.5)
            // Left as the other tests expect them, while the keyboard is still on screen.
            showKeys(false)
        }
        addTeardownBlock { if record.exists, record.stringValue == "1" { turn(false) } }
        openHome()
        XCTAssertEqual(record.stringValue, "0", "Recording is on without anybody having asked for it")
        type(["c", "a", "t"])
        openHome()
        turn(true)
        XCTAssertEqual(clear.label, "Clear 0 recorded keys", "Keys were kept while recording was off")
        type(["d", "o", "g", "delete"])
        openHome()
        XCTAssertEqual(clear.label, "Clear 4 recorded keys")
        clear.tap()
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(clear.label, "Clear 0 recorded keys")
        type(["s", "o"])
        openHome()
        XCTAssertEqual(clear.label, "Clear 2 recorded keys", "After clearing, recording goes on")
        turn(false)
        type(["n", "o"])
        openHome()
        turn(true)
        XCTAssertEqual(clear.label, "Clear 0 recorded keys", "Turning it off did not delete the keys, or did not stop the recording")
        // Off again for the tests that follow, from where the switch is known to be in reach.
        openHome()
        turn(false)
    }

    /// After a dictation the bar is what it was before it: no Undo (cancel covers a dictation gone wrong,
    /// the delete key covers edits), and its keys all there, on screen and apart from each other.
    func testNoUndoAfterADictation() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)
        assertIsTheSentence(dictate(in: reminders, field: field).text)
        Thread.sleep(forTimeInterval: 1.5)

        let undo = keyboard.descendants(matching: .any).matching(identifier: "undo-button").firstMatch
        XCTAssertFalse(undo.exists, "Undo is offered after a dictation")
        XCTAssertFalse(statusText.localizedCaseInsensitiveContains("undo"), "The bar still speaks of Undo: \(statusText)")

        let screen = E2E.springboard.frame
        var keys: [(name: String, frame: CGRect)] = []
        for name in ["record-button", "delete-button", "return-button"] {
            let key = keyboard.descendants(matching: .any).matching(identifier: name).firstMatch
            XCTAssertTrue(key.exists && key.isHittable, "\(name) is not on the bar after a dictation")
            XCTAssertTrue(screen.contains(key.frame), "\(name) is partly off screen: \(key.frame)")
            XCTAssertGreaterThanOrEqual(min(key.frame.width, key.frame.height), 30, "\(name) is too small to tap: \(key.frame)")
            keys.append((name, key.frame))
        }
        for (index, one) in keys.enumerated() {
            for other in keys[(index + 1)...] {
                XCTAssertFalse(one.frame.intersects(other.frame), "\(one.name) and \(other.name) overlap")
            }
        }
        E2E.note("bar after a dictation: " + keys.map { "\($0.name) \($0.frame)" }.joined(separator: ", "))

        // The delete key still edits what was dictated.
        let before = fieldText(field)
        keyboard.descendants(matching: .any).matching(identifier: "delete-button").firstMatch.tap()
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(fieldText(field), String(before.dropLast()), "Delete did not remove one character after a dictation")
    }

    /// The bars have to be on screen in every recording, not only the one that opened the app.
    func testWaveformIsDrawnWhenTheSessionIsAlreadyOn() {
        var (reminders, _) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)

        // A keyboard that starts fresh while the app is already listening.
        (reminders, _) = focusRemindersField()
        showStrip(in: reminders)
        for round in 1...2 {
            XCTAssertFalse(startRecording(in: reminders), "The session was on, yet the app opened")
            Thread.sleep(forTimeInterval: 2.5)
            XCTAssertGreaterThan(whiteShareOfRecordButton(), 0.03, "Recording \(round): no waveform bars are visible in the record button")
            cancelButton.tap()
            waitForButtonState("idle", timeout: 6)
        }
    }

    /// The same in a second app, where the strip can only be driven by screen position.
    func testWaveformIsDrawnInASecondApp() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)
        assertIsTheSentence(dictate(in: reminders, field: field).text)

        let (safari, _) = focusSafariField()
        guard let point = Self.recordPoint else { return XCTFail("The record button's position is not known") }
        let button = safari.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y))
        Thread.sleep(forTimeInterval: 2)
        button.tap()
        Thread.sleep(forTimeInterval: 3)
        let share = whiteShareOfRecordButton()
        button.tap()
        XCTAssertGreaterThan(share, 0.03, "No waveform bars are visible in the record button in the second app")
    }

    /// The user switches to the system keyboard and back with the globe key, in the same field.
    func testSwitchingKeyboardsAndBackStillInsertsText() {
        let (reminders, field) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)
        assertIsTheSentence(dictate(in: reminders, field: field).text)

        switchToSystemKeyboardAndBack(in: reminders)
        assertIsTheSentence(dictateBlind(in: reminders, field: field))

        switchToSystemKeyboardAndBack(in: reminders)
        assertIsTheSentence(dictateBlind(in: reminders, field: field))
    }

    /// Behavior 2: the waveform moves with the sound, so the user can see the microphone hears them.
    func testWaveformReactsToSound() {
        let (reminders, _) = focusRemindersField()
        showStrip(in: reminders)
        ensureSessionIsOn(in: reminders)

        var quietBefore: [Double] = []
        var loud: [Double] = []
        var quietAfter: [Double] = []
        func peak() -> Double { Double(waveform.stringValue) ?? -1 }

        recordButton.tap()
        waitForButtonState("recording", timeout: 5)
        let started = Date()
        if E2E.audioMode == "mic" {
            // Silence, then the Mac speaks, then silence.
            while Date().timeIntervalSince(started) < 2.5 { quietBefore.append(peak()) }
            FileManager.default.createFile(atPath: "\(E2E.directory)/speak-request", contents: nil)
            while FileManager.default.fileExists(atPath: "\(E2E.directory)/speak-request") { loud.append(peak()) }
            let done = Date()
            while Date().timeIntervalSince(done) < 6 { if Date().timeIntervalSince(done) > 4 { quietAfter.append(peak()) } }
        } else {
            // The recording plays from the moment recording starts, then turns into silence.
            while Date().timeIntervalSince(started) < E2E.speechSeconds - 0.5 { loud.append(peak()) }
            while Date().timeIntervalSince(started) < E2E.speechSeconds + 6 {
                if Date().timeIntervalSince(started) > E2E.speechSeconds + 4 { quietAfter.append(peak()) }
            }
        }
        XCTAssertEqual(buttonState, "recording", "The strip left the listening state while recording")
        E2E.note("waveform quietBefore=\(quietBefore) loud=\(loud) quietAfter=\(quietAfter)")

        let loudest = loud.max() ?? -1
        let floor = (quietBefore + quietAfter).max() ?? -1
        XCTAssertFalse(quietAfter.isEmpty || loud.isEmpty, "Could not read the waveform")
        XCTAssertGreaterThan(loudest, 0.3, "The waveform stayed flat while sound was coming in")
        XCTAssertGreaterThan(loudest - floor, 0.2, "The waveform during sound (\(loudest)) is not clearly above silence (\(floor))")
        XCTAssertLessThan(quietAfter.max() ?? 1, loudest - 0.2, "The waveform did not fall back when the sound stopped")

        recordButton.tap()
        XCTAssertTrue(buttonState == "processing" || buttonState == "idle", "After stop the button is \(buttonState)")
        waitForButtonState("idle", timeout: 60)
    }

    // MARK: - Home and Help

    /// Home keeps to what is used every day. What it used to have further down is one tap away, on Help:
    /// the field to try the keyboard in, the diagnostics log, and the typing switch with its Clear button.
    func testHelpHoldsWhatLeftHome() {
        showHome()
        for identifier in ["scratch-field", "share-diagnostics", "record-typing", "clear-typing"] {
            XCTAssertFalse(app.descendants(matching: .any).matching(identifier: identifier).firstMatch.exists, "\(identifier) is still on Home")
        }
        XCTAssertTrue(app.buttons["Record"].firstMatch.isHittable, "Home's record button is not on screen")

        // What the Action Button row says.
        app.buttons["action-button-row"].firstMatch.scrollToAndTap(in: app)
        let explanation = app.staticTexts["action-button-text"].firstMatch
        XCTAssertTrue(explanation.waitForExistence(timeout: 5), "The Action Button row explains nothing")
        XCTAssertTrue(explanation.label.contains("Start dictation session"), "The shortcut is not named: \(explanation.label)")
        app.buttons["action-button-done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["help-row"].firstMatch.waitForExistence(timeout: 5), "Home did not come back after the explanation")

        showHelp()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "scratch-field").firstMatch.exists, "Help has no field to try the keyboard in")
        for identifier in ["share-diagnostics", "record-typing", "clear-typing"] {
            let element = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
            for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(element.exists && element.isHittable, "\(identifier) cannot be reached on Help")
        }
        // The privacy facts moved with the switch.
        let privacy = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Nobody gets them unless you share the diagnostics log'")).firstMatch
        XCTAssertTrue(privacy.exists, "Help does not say who gets the recorded keys")

        showHome()
        XCTAssertTrue(app.buttons["Record"].firstMatch.waitForExistence(timeout: 5), "Back on Home there is no record button")
    }

    /// How long the session stays on is chosen from the "Stay ready for" row, and the choice is kept
    /// when the app is closed.
    func testKeepAliveChoiceIsKept() {
        addTeardownBlock { [self] in
            app.terminate()
            app.launch()
            var isBack = false
            for _ in 0..<3 where !isBack { isBack = chooseKeepAlive("1 hour") }
            E2E.note("keep-alive back to 1 hour: \(isBack)")
        }
        showHome()
        for title in ["15 min", "Always"] {
            XCTAssertTrue(chooseKeepAlive(title), "\(title) was tapped and is not chosen")
            app.terminate()
            app.launch()
            XCTAssertTrue(keepAlivePicker.waitForExistence(timeout: 10), "Home did not show")
            XCTAssertEqual(keepAlivePicker.stringValue, title, "The choice was not kept when the app was closed")
        }
    }

    /// The keyboard opens BetterWisper to start the microphone. Whatever page the app was left on, the user
    /// then sees Home, which says that it is recording and to swipe back.
    func testRecordingFromTheKeyboardShowsHomeNotHelp() {
        app.terminate()
        app.launch()
        let turnOn = app.buttons["Turn on"].firstMatch, turnOff = app.buttons["Turn off"].firstMatch
        if turnOff.waitForExistence(timeout: 5) { turnOff.tap() }
        XCTAssertTrue(turnOn.waitForExistence(timeout: 10), "The session is not off to begin with")
        showHelp()

        let (reminders, _) = focusRemindersField()
        showStrip(in: reminders)
        // Fails by itself when the app opens and does not say "Recording".
        XCTAssertTrue(startRecording(in: reminders), "The record tap did not open BetterWisper although the session was off")
        XCTAssertTrue(cancelButton.waitForExistence(timeout: 3), "No cancel button while recording")
        cancelButton.tap()
        waitForButtonState("idle", timeout: 6)
        app.activate()
        XCTAssertTrue(app.buttons["help-row"].firstMatch.waitForExistence(timeout: 5), "BetterWisper was opened by the keyboard and is not on Home")
    }

    // MARK: - Setup

    private func setUpAsNewUser() throws {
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
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 5))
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

extension FastTouches {
    static func playing(_ touches: [FastTouch], file: StaticString = #filePath, line: UInt = #line) {
        do { try FastTouches.play(touches) } catch { XCTFail("Could not play the touches: \(error)", file: file, line: line) }
    }
}
