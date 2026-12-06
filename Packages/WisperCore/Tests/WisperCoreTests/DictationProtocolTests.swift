import XCTest
@testable import WisperCore

final class DictationProtocolTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func makeStore() -> SharedStore {
        let name = "WisperCoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return SharedStore(defaults: defaults)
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
