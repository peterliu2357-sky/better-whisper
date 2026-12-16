import XCTest

/// App A, app B, and back to A: is there a keyboard, and does it type? The same trip with any keyboard, because
/// the list of keyboards is set from outside before the run. See run.sh.
final class ReturnTests: XCTestCase {
    func testReturn() throws {
        continueAfterFailure = true
        let environment = ProcessInfo.processInfo.environment
        let trips = Int(environment["BENCH_TRIPS"] ?? "") ?? 8, folder = environment["BENCH_OUT"] ?? NSTemporaryDirectory()
        let reminders = XCUIApplication(bundleIdentifier: "com.apple.reminders"), safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        var lines: [String] = []
        for trip in 1...trips {
            safari.terminate(); reminders.terminate(); reminders.activate()
            let title = reminders.textFields.matching(NSPredicate(format: "identifier == 'Quick Entry Title Field'")).firstMatch
            for _ in 0..<6 where !title.exists {
                for label in ["Continue", "Not Now", "New Reminder"] where reminders.buttons[label].firstMatch.exists { reminders.buttons[label].firstMatch.tap(); break }
                sleep(1)
            }
            let focused = reminders.textFields.matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
            guard focused.waitForExistence(timeout: 5) else { lines.append("trip \(trip): no field"); continue }
            sleep(2)
            let first = look("\(folder)/trip\(trip)-1-first.png")

            safari.activate()
            for label in ["Continue", "Not Now"] where safari.buttons[label].waitForExistence(timeout: 1) { safari.buttons[label].firstMatch.tap() }
            let address = [safari.textFields["Address"], safari.textFields["TabBarItemTitle"], safari.textFields["URL"], safari.textFields.firstMatch].first { $0.waitForExistence(timeout: 2) }
            address?.tap()
            sleep(UInt32(environment["BENCH_WAIT"] ?? "") ?? 2)
            let second = look("\(folder)/trip\(trip)-2-second.png")

            reminders.activate()
            sleep(2)
            let back = look("\(folder)/trip\(trip)-3-back.png")
            let field = focused.exists ? focused : title
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            sleep(2)
            let tapped = look("\(folder)/trip\(trip)-4-tapped.png")
            // What brings it back? The other field of the same form, and leaving for the Home Screen.
            let notes = reminders.descendants(matching: .any).matching(NSPredicate(format: "identifier CONTAINS[c] 'Notes' OR label == 'Notes' OR placeholderValue == 'Notes'")).firstMatch
            var other = "no notes field"
            if notes.exists { notes.tap(); sleep(2); other = look("\(folder)/trip\(trip)-5-notes.png") }
            XCUIDevice.shared.press(.home); sleep(2)
            reminders.activate(); sleep(3)
            let home = look("\(folder)/trip\(trip)-6-home.png")
            (focused.exists ? focused : title).coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap(); sleep(2)
            let homeTapped = look("\(folder)/trip\(trip)-7-home-tapped.png")
            lines.append("trip \(trip): first \(first) second \(second) back \(back) after a tap \(tapped) | notes \(other) | home \(home) tapped \(homeTapped)")
            print("RETURN", lines.last!)
        }
        try lines.joined(separator: "\n").write(toFile: "\(folder)/trips.txt", atomically: true, encoding: .utf8)
    }

    /// Whether the lowest part of the screen is the grey of a keyboard.
    private func look(_ path: String) -> String {
        let shot = XCUIScreen.main.screenshot()
        try? shot.pngRepresentation.write(to: URL(fileURLWithPath: path))
        guard let image = shot.image.cgImage else { return "?" }
        var bytes = [UInt8](repeating: 0, count: 40 * 40 * 4)
        let context = CGContext(data: &bytes, width: 40, height: 40, bitsPerComponent: 8, bytesPerRow: 160, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: 40, height: 40))
        // The lowest quarter. A keyboard is (226, 227, 232) between its keys.
        var grey = 0
        for at in stride(from: 30 * 160, to: 40 * 160, by: 4) where (205...240).contains(Int(bytes[at])) && Int(bytes[at + 2]) > Int(bytes[at]) + 2 { grey += 1 }
        return grey > 60 ? "yes(\(grey))" : "NO(\(grey))"
    }
}
