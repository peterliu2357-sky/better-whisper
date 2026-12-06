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
        app.status = DictationStatus(phase: .recording, heartbeat: now, acknowledgedCommandID: command.id)
        XCTAssertEqual(keyboard.status.acknowledgedCommandID, command.id)
        XCTAssertEqual(keyboard.status.phase, .recording)
    }

    func testPendingCommandRepostsThenGivesUp() {
        let command = DictationCommand(kind: .stop, issuedAt: now)
        var pending = PendingCommand(command: command)
        let unacknowledged = DictationStatus(phase: .recording, heartbeat: now)
        XCTAssertEqual(pending.step(status: unacknowledged, now: now.addingTimeInterval(0.2)), .wait)
        XCTAssertEqual(pending.step(status: unacknowledged, now: now.addingTimeInterval(0.7)), .repost)
        pending.posts = 2
        XCTAssertEqual(pending.step(status: unacknowledged, now: now.addingTimeInterval(0.7)), .wait)
        XCTAssertEqual(pending.step(status: unacknowledged, now: now.addingTimeInterval(3.1)), .giveUp)
        let acknowledged = DictationStatus(phase: .transcribing, heartbeat: now, acknowledgedCommandID: command.id)
        XCTAssertEqual(pending.step(status: acknowledged, now: now.addingTimeInterval(3.1)), .acknowledged)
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

    func testRecordTapOpensAppWhenItIsNotListening() {
        let stale = DictationStatus(phase: .idle, heartbeat: now.addingTimeInterval(-10))
        XCTAssertEqual(recordTapAction(status: stale, now: now), .openApp)
        XCTAssertEqual(recordTapAction(status: DictationStatus(), now: now), .openApp)
    }

    func testRecordTapTogglesWhileAppListens() {
        var status = DictationStatus(phase: .idle, heartbeat: now)
        XCTAssertEqual(recordTapAction(status: status, now: now), .send(.start))
        status.phase = .recording
        XCTAssertEqual(recordTapAction(status: status, now: now), .send(.stop))
        status.phase = .transcribing
        XCTAssertEqual(recordTapAction(status: status, now: now), .wait)
    }

    func testResultIsInsertedOnce() {
        let store = makeStore()
        store.status = DictationStatus(lastResult: DictationResult(text: "你好 world", createdAt: now))
        XCTAssertEqual(store.takeResult(now: now)?.text, "你好 world")
        XCTAssertNil(store.takeResult(now: now))
    }

    func testOldResultIsDroppedNotInserted() {
        let store = makeStore()
        store.status = DictationStatus(lastResult: DictationResult(text: "late", createdAt: now))
        XCTAssertNil(store.takeResult(now: now.addingTimeInterval(600)))
        XCTAssertNil(store.takeResult(now: now))
    }

    func testStaleCommandIsNotFresh() {
        let command = DictationCommand(kind: .start, issuedAt: now)
        XCTAssertTrue(command.isFresh(now: now.addingTimeInterval(1)))
        XCTAssertFalse(command.isFresh(now: now.addingTimeInterval(60)))
    }
}
