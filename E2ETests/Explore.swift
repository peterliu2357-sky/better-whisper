import XCTest

final class Explore: XCTestCase {
    func testExplore() throws {
        let dir = ProcessInfo.processInfo.environment["BW_E2E_DIR"] ?? NSTemporaryDirectory()
        func dump(_ name: String, _ a: XCUIApplication) {
            try? a.debugDescription.write(toFile: "\(dir)/dump-\(name).txt", atomically: true, encoding: .utf8)
        }
        let app = XCUIApplication(bundleIdentifier: "com.peterliu.wisper")
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.launch()
        sleep(2)
        dump("1-onboarding", app)
        app.buttons["Allow"].firstMatch.tap()
        sleep(2)
        dump("2-mic-alert", springboard)
        app.buttons["Open Settings"].firstMatch.tap()
        sleep(3)
        dump("3-settings", settings)
    }
}
