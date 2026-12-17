import XCTest

/// Measures a keyboard: where its keys are said to be, and what a tap at every point types.
/// What to do comes from the environment; see ../run.sh.
final class KeyBench: XCTestCase {
    let env = ProcessInfo.processInfo.environment
    var out: String { env["BENCH_OUT"]! }
    var run: String { env["BENCH_NAME"]! }
    var ours: Bool { env["BENCH_KEYBOARD"]!.contains("wisper") }
    let app = XCUIApplication()
    let extensionApp = XCUIApplication(bundleIdentifier: "com.peterliu.wisper.keyboard")
    var orientation: UIInterfaceOrientation { env["BENCH_LANDSCAPE"] == "1" ? .landscapeRight : .portrait }

    override func setUp() {
        continueAfterFailure = true
        FileManager.default.createFile(atPath: "\(out)/\(run).log", contents: nil)
        app.launchEnvironment = ["BENCH_LOG": "\(out)/\(run).log"].merging(env.filter { $0.key.hasPrefix("BENCH_") && $0.key != "BENCH_LOG" }) { a, _ in a }
        app.launch()
        sleep(1)
        // How the phone is held is set beforehand: XCUIDevice.orientation is not reliable on the iPhone Duo.
        sleep(3)
        let wide = app.windows.firstMatch.frame.width > app.windows.firstMatch.frame.height
        XCTAssertEqual(wide, env["BENCH_LANDSCAPE"] == "1", "The phone is not held the way this run is for")
    }

    /// The Duo has two screens; the other one is black.
    var screen: XCUIScreen { let all = XCUIScreen.screens; return all[min(Int(env["BENCH_SCREEN"] ?? "0")!, all.count - 1)] }

    func shot(_ suffix: String) {
        try? screen.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(run)-\(suffix).png"))
    }

    /// Every key: how it is called and where it is.
    func keys() -> [[String: Any]] {
        func read(_ snapshot: XCUIElementSnapshot, _ rows: inout [[String: Any]]) {
            let f = snapshot.frame
            if [.key, .button].contains(snapshot.elementType) || snapshot.identifier.hasPrefix("key-") {
                rows.append(["id": snapshot.identifier, "label": snapshot.label, "type": snapshot.elementType.rawValue,
                             "x": f.minX, "y": f.minY, "w": f.width, "h": f.height])
            }
            snapshot.children.forEach { read($0, &rows) }
        }
        var rows: [[String: Any]] = []
        if ours, let s = try? extensionApp.snapshot() { read(s, &rows) }
        if !ours, let s = try? app.keyboards.firstMatch.snapshot() { read(s, &rows) }
        return rows
    }

    func save(_ layer: String) {
        let f = app.frame
        let k = ours ? extensionApp.frame : app.keyboards.firstMatch.frame
        let data: [String: Any] = ["screen": [f.width, f.height], "keyboard": [k.minX, k.minY, k.width, k.height], "keys": keys()]
        try? JSONSerialization.data(withJSONObject: data, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: "\(out)/\(run)-\(layer).json"))
        shot(layer)
    }

    func tapKey(_ names: [String]) {
        let p = NSPredicate(format: "identifier IN %@ OR label IN %@", names, names)
        let e = (ours ? extensionApp : app.keyboards.firstMatch).descendants(matching: .any).matching(p).firstMatch
        XCTAssertTrue(e.waitForExistence(timeout: 3), "no key \(names)")
        e.tap()
        usleep(700_000)
    }

    func openOurKeys() {
        guard ours else { return }
        let e = extensionApp.buttons["expand-button"].firstMatch
        XCTAssertTrue(e.waitForExistence(timeout: 5), "our keyboard is not up")
        if e.value as? String != "expanded" { e.tap(); sleep(1) }
    }

    func testFrames() {
        openOurKeys()
        try? app.debugDescription.write(toFile: "\(out)/\(run)-tree.txt", atomically: true, encoding: .utf8)
        try? Touches.selectors().joined(separator: "\n").write(toFile: "\(out)/selectors.txt", atomically: true, encoding: .utf8)
        save("letters")
        tapKey(ours ? ["key-shift"] : ["shift"]); save("shifted")
        tapKey(ours ? ["key-shift"] : ["shift"])
        tapKey(ours ? ["key-layer-numbers"] : ["more", "numbers"]); save("numbers")
        tapKey(ours ? ["key-layer-symbols"] : ["shift", "symbols"]); save("symbols")
        tapKey(ours ? ["key-layer-letters"] : ["more", "letters"])
    }

    /// Plays the taps in BENCH_TAPS, a JSON list of batches: {"points": [[x, y]...], "times": [...]}.
    /// The first tap of each batch is on a known key, which ties the clock of the taps to that of the field.
    func testTaps() throws {
        openOurKeys()
        shot("before")
        print("DISPLAYS", XCUIScreen.screens.map { "\($0) \($0.value(forKey: "displayID") ?? "?")" })
        let batches = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: env["BENCH_TAPS"]!))) as! [[String: Any]]
        var starts: [Double] = []
        for batch in batches {
            let points = (batch["points"] as! [[Double]]).map { NSValue(cgPoint: CGPoint(x: $0[0], y: $0[1])) }
            starts.append(ProcessInfo.processInfo.systemUptime)
            do { try Touches.play(points, at: (batch["times"] as! [Double]).map { NSNumber(value: $0) }, held: batch["held"] as? Double ?? 0.1, orientation: Int(env["BENCH_TOUCH"] ?? "") ?? orientation.rawValue) }
            catch { XCTFail("\(error)") }
            usleep(UInt32((Double(env["BENCH_PAUSE"] ?? "0.4")!) * 1e6))
        }
        try JSONSerialization.data(withJSONObject: starts).write(to: URL(fileURLWithPath: "\(out)/\(run)-starts.json"))
        shot("after")
    }

    /// Plays BENCH_SCRIPT, a list of cases: {"name", "env": {}, "steps": [{"path": [[x, y, time]...], "up": time} or {"taps": [[x, y]...]}
    /// or {"wait": seconds}, each with an optional "shot": [seconds...] during the step, "label"]}. Afterwards the field's text is noted.
    func testScript() throws {
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: env["BENCH_SCRIPT"]!))) as! [[String: Any]]
        var results: [[String: Any]] = []
        for one in cases {
            let name = one["name"] as! String
            app.terminate()
            app.launchEnvironment.merge(["BENCH_KEEP": "1"]) { _, b in b }
            let extra = one["env"] as? [String: String] ?? [:]
            for key in ["BENCH_TYPE", "BENCH_CAPITALS", "BENCH_RETURN", "BENCH_LOOK", "BENCH_AUTO_RETURN", "BENCH_SECURE", "BENCH_PLAIN", "BENCH_SMART", "BENCH_QUOTES", "BENCH_DASHES", "BENCH_ASSISTED", "BENCH_TEXT", "BENCH_FONT", "BENCH_HEIGHT"] { app.launchEnvironment[key] = extra[key] }
            app.launch()
            sleep(2)
            var texts: [[String: Any]] = []
            // iOS does not give every field to a keyboard from an app.
            if ours {
                let system = app.keyboards.count > 0
                texts.append(["step": "whose keyboard", "text": system ? "the system's" : "ours", "begin": 0, "end": 0])
                if !system { openOurKeys() }
            }
            for (index, step) in ((one["steps"] as? [[String: Any]]) ?? []).enumerated() {
                let label = step["label"] as? String ?? "\(index)"
                let begin = ProcessInfo.processInfo.systemUptime
                let done = DispatchSemaphore(value: 0)
                DispatchQueue.global().async {
                    if let path = step["path"] as? [[Double]] { try? Touches.trace(path.map { NSValue(cgPoint: CGPoint(x: $0[0], y: $0[1])) }, at: path.map { NSNumber(value: $0[2]) }, up: step["up"] as! Double) }
                    if let taps = step["taps"] as? [[Double]] { try? Touches.play(taps.map { NSValue(cgPoint: CGPoint(x: $0[0], y: $0[1])) }, at: taps.indices.map { NSNumber(value: Double($0) * 0.15) }, held: step["held"] as? Double ?? 0.1, orientation: 1) }
                    if let wait = step["wait"] as? Double { usleep(UInt32(wait * 1e6)) }
                    done.signal()
                }
                for at in step["shot"] as? [Double] ?? [] {
                    let left = begin + at - ProcessInfo.processInfo.systemUptime
                    if left > 0 { usleep(UInt32(left * 1e6)) }
                    shot("\(name)-\(label)-\(at)")
                }
                done.wait()
                usleep(500_000)
                let text = app.textViews["bench-field"].firstMatch.value as? String ?? ""
                texts.append(["step": label, "text": text, "begin": begin, "end": ProcessInfo.processInfo.systemUptime])
            }
            shot("\(name)-end")
            if one["keys"] as? Bool == true, !ours { save(name) }
            results.append(["name": name, "steps": texts])
            try JSONSerialization.data(withJSONObject: results, options: .prettyPrinted).write(to: URL(fileURLWithPath: "\(out)/\(run)-results.json"))
        }
    }
}
