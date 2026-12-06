import XCTest
final class Scratch: XCTestCase {
    func testScratch() {
        let r = E2E.reminders
        r.launch()
        if r.buttons["Continue"].waitForExistence(timeout: 3) { r.buttons["Continue"].tap() }
        sleep(1)
        r.buttons["New Reminder"].firstMatch.tap()
        if r.buttons["Not Now"].waitForExistence(timeout: 3) { r.buttons["Not Now"].tap(); sleep(1); r.buttons["New Reminder"].firstMatch.tap() }
        sleep(2)
        E2E.dump("s1-reminders-editing", r)
        E2E.dump("s1-springboard", E2E.springboard)
        for i in 0..<4 {
            let globe = r.buttons["Next keyboard"].firstMatch
            guard globe.exists else { break }
            let scale = r.frame.width / r.keyboards.firstMatch.frame.width
            let f = globe.frame
            E2E.note("globe \(f) scale \(scale) value \(globe.stringValue)")
            r.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX * scale, dy: f.midY * scale)).tap()
            sleep(2)
            E2E.dump("s3-after-globe-\(i)", r)
        }
    }
}
