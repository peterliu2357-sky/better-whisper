import XCTest
@testable import WisperCore

final class DictationProtocolTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func makeStore() -> SharedStore {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("WisperCoreTests-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return SharedStore(directory: directory)
    }

    /// The app and the keyboard are separate processes, each with its own store value.
    func testSecondStoreSeesWritesImmediately() {
        let app = makeStore()
        let keyboard = app
        let command = DictationCommand(kind: .stop, issuedAt: now)
        keyboard.command = command
        XCTAssertEqual(app.command, command)
        app.status = DictationStatus(phase: .recording, acknowledgedCommandID: command.id)
        XCTAssertEqual(keyboard.status.acknowledgedCommandID, command.id)
        XCTAssertEqual(keyboard.status.phase, .recording)
    }

    func testUnansweredStopKeepsSignallingThenGivesUp() {
        let command = DictationCommand(kind: .stop, issuedAt: now)
        var pending = PendingCommand(command: command)
        let unacknowledged = DictationStatus(phase: .recording)
        XCTAssertEqual(pending.step(status: unacknowledged, now: now.addingTimeInterval(0.2)), .wait)
        XCTAssertEqual(pending.step(status: unacknowledged, now: now.addingTimeInterval(0.4)), .repost)
        pending.posts = 2
        XCTAssertEqual(pending.step(status: unacknowledged, now: now.addingTimeInterval(0.4)), .wait)
        XCTAssertEqual(pending.step(status: unacknowledged, now: now.addingTimeInterval(3)), .repost)
        XCTAssertEqual(pending.step(status: unacknowledged, now: now.addingTimeInterval(4.1)), .giveUp)
        let acknowledged = DictationStatus(phase: .transcribing, acknowledgedCommandID: command.id)
        XCTAssertEqual(pending.step(status: acknowledged, now: now.addingTimeInterval(4.1)), .acknowledged)
    }

    /// The keyboard opens the app only after a start went unanswered, and soon enough to feel like one tap.
    func testUnansweredStartGivesUpQuickly() {
        let pending = PendingCommand(command: DictationCommand(kind: .start, issuedAt: now))
        XCTAssertEqual(pending.step(status: DictationStatus(), now: now.addingTimeInterval(1.0)), .repost)
        XCTAssertEqual(pending.step(status: DictationStatus(), now: now.addingTimeInterval(1.3)), .giveUp)
    }

    func testAppCountsAsListeningWhileItsHeartbeatIsRecent() {
        let store = makeStore()
        XCTAssertFalse(store.isAppListening(now: now))
        store.heartbeat = now
        XCTAssertTrue(store.isAppListening(now: now.addingTimeInterval(4)))
        XCTAssertFalse(store.isAppListening(now: now.addingTimeInterval(10)))
        store.heartbeat = nil
        XCTAssertFalse(store.isAppListening(now: now))
    }

    func testWaveformBarsFollowLoudness() {
        XCTAssertEqual(AudioLevels.bar(forRMS: 0), 0)
        XCTAssertLessThan(AudioLevels.bar(forRMS: 0.001), 0.05)
        XCTAssertGreaterThan(AudioLevels.bar(forRMS: 0.05), 0.5)
        XCTAssertEqual(AudioLevels.bar(forRMS: 1), 1)

        var levels = AudioLevels()
        for _ in 0..<40 { levels.append(rms: 0.0005, now: now) }
        XCTAssertEqual(levels.bars.count, AudioLevels.capacity)
        let quietPeak = levels.peak
        levels.append(rms: 0.1, now: now)
        XCTAssertGreaterThan(levels.peak, quietPeak + 0.4)
        XCTAssertTrue(levels.isLive(now: now.addingTimeInterval(0.5)))
        XCTAssertFalse(levels.isLive(now: now.addingTimeInterval(2)))
    }

    func testLogKeepsLinesFromBothProcessesInOrder() {
        let store = makeStore()
        store.log(.keyboard, "tap record", now: now)
        store.log(.app, "start recording", now: now.addingTimeInterval(1))
        let lines = store.logText.split(separator: "\n")
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].hasSuffix("KBD tap record"))
        XCTAssertTrue(lines[1].hasSuffix("APP start recording"))
    }

    func testTrimKeepsTheNewestLines() {
        let store = makeStore()
        for index in 0..<2000 { store.log(.app, "event \(index) with some padding to fill the file", now: now) }
        store.trimLog()
        let lines = store.logText.split(separator: "\n")
        XCTAssertEqual(lines.count, 1000)
        XCTAssertTrue(lines.last!.contains("event 1999 "))
    }

    /// A stale reading must never by itself send the user to the app: the keyboard asks first.
    func testRecordTapAsksToStartWhenTheAppLooksAbsent() {
        XCTAssertEqual(recordTapCommand(phase: .idle, appIsListening: false), .start)
        XCTAssertEqual(recordTapCommand(phase: .recording, appIsListening: false), .start)
    }

    func testRecordTapTogglesWhileAppListens() {
        XCTAssertEqual(recordTapCommand(phase: .idle, appIsListening: true), .start)
        XCTAssertEqual(recordTapCommand(phase: .recording, appIsListening: true), .stop)
        XCTAssertNil(recordTapCommand(phase: .transcribing, appIsListening: true))
    }

    func testResultIsInsertedOnce() {
        let store = makeStore()
        store.status = DictationStatus(lastResult: DictationResult(text: "你好 world", createdAt: now))
        XCTAssertEqual(store.takeResult(now: now)?.text, "你好 world")
        XCTAssertNil(store.takeResult(now: now))
    }

    func testOldResultIsDroppedNotInserted() {
        let store = makeStore()
        store.status = DictationStatus(lastResult: DictationResult(text: "tried in the app", createdAt: now, isForKeyboard: false))
        XCTAssertNil(store.takeResult(now: now), "A dictation made in the app's Try it was handed to a keyboard")
        store.status = DictationStatus(lastResult: DictationResult(text: "late", createdAt: now))
        XCTAssertNil(store.takeResult(now: now.addingTimeInterval(600)))
        XCTAssertNil(store.takeResult(now: now))
    }

    func testStaleCommandIsNotFresh() {
        let command = DictationCommand(kind: .start, issuedAt: now)
        XCTAssertTrue(command.isFresh(now: now.addingTimeInterval(1)))
        XCTAssertFalse(command.isFresh(now: now.addingTimeInterval(60)))
    }

    func testAStartWaitsLongerWhenTheAppWasListeningAMomentAgo() {
        let now = Date()
        let pending = PendingCommand(command: DictationCommand(kind: .start, issuedAt: now), appWasListening: true)
        // A stalled app is not a dead app: no opening it over the user's work after 1.2 s.
        XCTAssertNotEqual(pending.step(status: DictationStatus(), now: now.addingTimeInterval(3)), .giveUp)
        XCTAssertEqual(pending.step(status: DictationStatus(), now: now.addingTimeInterval(4.6)), .giveUp)
    }
}
