import XCTest
@testable import BetterWisper

final class SessionActivityTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func state(endsAt: Date?) -> SessionActivityAttributes.ContentState {
        .init(endsAt: endsAt, isRecording: false)
    }

    func testCountsDownToAnEndThatIsStillAhead() {
        let end = now.addingTimeInterval(600)
        XCTAssertEqual(state(endsAt: end).countdown(from: now), now...end)
    }

    /// The Live Activity is drawn again at the moment the session ends, and after it.
    func testNoCountdownOnceTheEndHasCome() {
        XCTAssertNil(state(endsAt: now).countdown(from: now))
        XCTAssertNil(state(endsAt: now.addingTimeInterval(-0.001)).countdown(from: now))
    }

    func testNoCountdownForASessionThatStaysOn() {
        XCTAssertNil(state(endsAt: nil).countdown(from: now))
    }
}
