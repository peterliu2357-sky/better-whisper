import XCTest

/// Both keyboards side by side, read from the pixels of the screen: every key of every layer.
///
/// They measure the phone as it is held. A test cannot fold or turn the iPhone Duo, so the full run covers it
/// closed and upright, and the three other ways are set by hand: see scripts/e2e.sh.
final class KeyGeometryE2ETests: XCTestCase {
    private let host = XCUIApplication(bundleIdentifier: "com.peterliu.wisper.e2e.field")
    private var field: XCUIElement { host.textViews["keyboard-field"].firstMatch }

    override func setUp() {
        continueAfterFailure = true
        E2E.restartKeyboardProcess()
    }

    override func tearDown() { host.terminate() }

    func testEveryKeyIsDrawnWhereTheSystemKeyboardDrawsIt() throws {
        let system = try layers(of: "en_US"), ours = try layers(of: "com.peterliu.wisper.keyboard")
        for name in ["letters", "123", "#+="] {
            let (its, mine) = (try XCTUnwrap(system[name]), try XCTUnwrap(ours[name]))
            for row in 0..<3 {
                XCTAssertEqual(mine[row].count, its[row].count, "\(name), row \(row + 1): not as many keys")
                for (index, (a, b)) in zip(mine[row], its[row]).enumerated() { compare(a, b, "\(name), row \(row + 1), key \(index + 1)") }
            }
            // The system has the globe, emoji and dictation keys in its bottom row, so only the outer keys are the same.
            compare(try XCTUnwrap(mine[3].first), try XCTUnwrap(its[3].first), "\(name), the layer key")
            compare(try XCTUnwrap(mine[3].last), try XCTUnwrap(its[3].last), "\(name), return")
        }
    }

    /// Where one row ends and the next begins, 2 points to either side. Measured on the system keyboard with lines of
    /// taps: 4.5 and 0.5 points below the middle of the gap, and 6 above it at the space bar.
    func testRowsBeginWhereTheSystemKeyboardsDo() throws {
        let rows = try show("com.peterliu.wisper.keyboard")
        let g = rows[1][4], pitch = rows[1][5].midX - g.midX
        // Off the middle of G, T is above and V below.
        let x = g.midX - pitch / 4
        for (index, (offset, above, below)) in [(4.5, "t", "g"), (0.5, "g", "v"), (-6.0, "v", " ")].enumerated() {
            let border = (rows[index][2].maxY + rows[index + 1][index == 2 ? 1 : 2].minY) / 2 + offset
            for (y, expected) in [(border - 2, above), (border + 2, below)] {
                let before = field.stringValue
                try tap(CGPoint(x: x, y: y))
                XCTAssertEqual(String(field.stringValue.dropFirst(before.count)), expected, "Rows \(index + 1) and \(index + 2): \(y - border) points from the border")
            }
        }
    }

    // MARK: Reading the screen

    private func compare(_ mine: CGRect, _ its: CGRect, _ name: String) {
        E2E.note("\(held) \(name): ours \(mine) system \(its)")
        for (side, a, b) in [("left", mine.minX, its.minX), ("right", mine.maxX, its.maxX), ("top", mine.minY, its.minY), ("bottom", mine.maxY, its.maxY)] {
            // Two pixels of the screen, and a little for how their edges are read. On the closed iPhone Duo iOS gives
            // a keyboard nothing of the outer 7 points, and the system's outer keys reach two pixels into them.
            let isCutOff = side == "left" && b < 8.5 || side == "right" && b > display.size.width - 8.5
            XCTAssertEqual(a, b, accuracy: isCutOff ? 1.1 : 0.8, "\(held) \(name): \(side) edge")
        }
    }

    private var held = ""

    private func layers(of keyboard: String) throws -> [String: [[CGRect]]] {
        var layers: [String: [[CGRect]]] = [:]
        layers["letters"] = try show(keyboard)
        for name in ["123", "#+="] {
            let rows = try XCTUnwrap(layers[name == "123" ? "letters" : "123"])
            let key = try XCTUnwrap(name == "123" ? rows[3].first : rows[2].first)
            try tap(CGPoint(x: key.midX, y: key.midY))
            Thread.sleep(forTimeInterval: 0.5)
            layers[name] = try read("\(keyboard.hasPrefix("com") ? "ours" : "system")-\(name == "123" ? "numbers" : "symbols")")
        }
        return layers
    }

    /// Opens the field with this keyboard and returns its rows of keys.
    private func show(_ keyboard: String) throws -> [[CGRect]] {
        host.terminate()
        host.launchEnvironment = ["FIELD_KEYBOARD": keyboard]
        host.launch()
        XCTAssertTrue(field.waitForExistence(timeout: 10), "The test field did not open")
        Thread.sleep(forTimeInterval: 2)
        if keyboard.hasPrefix("com") {
            let keys = E2E.keyboard.buttons["expand-button"].firstMatch
            XCTAssertTrue(keys.waitForExistence(timeout: 8), "BetterWisper's keyboard did not come up")
            if keys.stringValue != "expanded" { keys.tap(); Thread.sleep(forTimeInterval: 1) }
        }
        let rows = try read("\(keyboard.hasPrefix("com") ? "ours" : "system")-letters")
        try findTheTurn(rows)
        return rows
    }

    /// The keys on the screen, row by row: the white boxes of the four lowest rows.
    private func read(_ name: String) throws -> [[CGRect]] {
        var best: [[CGRect]] = []
        for (index, screen) in XCUIScreen.screens.enumerated() {
            let shot = screen.screenshot()
            for upsideDown in [false, true] {
                guard let pixels = Pixels(shot.image, upsideDown: upsideDown) else { continue }
                let rows = pixels.keyRows()
                guard rows.count == 4, rows.allSatisfy({ $0.count >= 3 }) else { continue }
                best = rows
                display = (index, pixels.size)
                held = "\(index == 0 ? "closed" : "open") \(pixels.size.width > pixels.size.height ? "sideways" : "upright"),"
                try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(E2E.directory)/geometry-\(held.dropLast().replacingOccurrences(of: " ", with: "-"))-\(name).png"))
            }
        }
        if best.isEmpty {
            for (index, screen) in XCUIScreen.screens.enumerated() {
                try? screen.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(E2E.directory)/geometry-unreadable-\(index)-\(name).png"))
            }
        }
        return try XCTUnwrap(best.isEmpty ? nil : best, "No keyboard can be read from the screen (\(name))")
    }

    // MARK: Touching it

    /// The screen the keyboard is on, the main one or the other, and its size as it is held.
    private var display: (index: Int, size: CGSize) = (0, .zero)

    /// Touches are given as if the phone were upright, and which way that is depends on how it was turned and on
    /// which of the iPhone Duo's screens is lit. Whichever way types a G is the right one.
    private var turn: (CGPoint, CGSize) -> CGPoint = { point, _ in point }

    private func findTheTurn(_ rows: [[CGRect]]) throws {
        let ways: [(CGPoint, CGSize) -> CGPoint] = display.size.width > display.size.height
            ? [{ CGPoint(x: $1.height - $0.y, y: $0.x) }, { CGPoint(x: $0.y, y: $1.width - $0.x) }]
            : [{ point, _ in point }, { CGPoint(x: $1.width - $0.x, y: $1.height - $0.y) }]
        let before = field.stringValue
        for way in ways {
            turn = way
            try tap(CGPoint(x: rows[1][4].midX, y: rows[1][4].midY))
            if field.stringValue == before + "g" { return }
        }
        XCTFail("No touch reaches the keyboard")
    }

    private func tap(_ point: CGPoint) throws {
        let number = display.index == 0 ? 0 : try XCTUnwrap(XCUIScreen.screens[display.index].value(forKey: "displayID") as? Int)
        try FastTouches.play([FastTouch(point: turn(point, display.size), down: 0, up: 0.06)], onDisplay: Int64(number))
        Thread.sleep(forTimeInterval: 0.5)
    }
}

/// A picture of the screen, pixel by pixel.
private struct Pixels {
    let size: CGSize
    private let bytes: [UInt8]
    private let width, height: Int
    private let scale: Double

    init?(_ image: UIImage, upsideDown: Bool) {
        // Drawn again, so that a picture taken with the phone turned is the right way up.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let size = image.size.width > 1000 ? CGSize(width: image.size.width / 3, height: image.size.height / 3) : image.size
        let drawn = UIGraphicsImageRenderer(size: size, format: format).image { context in
            if upsideDown {
                context.cgContext.translateBy(x: size.width, y: size.height)
                context.cgContext.rotate(by: .pi)
            }
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let picture = drawn.cgImage else { return nil }
        (width, height) = (picture.width, picture.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        self.bytes = bytes
        self.size = size
        scale = Double(width) / size.width
    }

    /// Halfway between the white of a key and the grey around it.
    private func isKey(_ x: Int, _ y: Int) -> Bool {
        let at = (y * width + x) * 4
        return bytes[at] > 240 && bytes[at + 1] > 240 && bytes[at + 2] > 242
    }

    private func runs(_ y: Int, longerThan least: Double) -> [(from: Int, to: Int)] {
        var runs: [(Int, Int)] = [], start: Int?
        for x in 0...width {
            let key = x < width && isKey(x, y)
            if key, start == nil { start = x }
            if !key, let from = start {
                // A letter's stroke can cross the line; the keys themselves are further apart.
                let next = (x..<min(width, x + Int(4 * scale))).first { isKey($0, y) }
                if next != nil { continue }
                if Double(x - from) > least * scale { runs.append((from, x)) }
                start = nil
            }
        }
        return runs
    }

    /// Above the letters, where a key is plain from side to side.
    private func line(_ band: (top: Int, bottom: Int)) -> Int { band.top + Int(Double(band.bottom - band.top) * 0.14) }

    /// The lowest four bands of keys, top to bottom, each from left to right.
    func keyRows() -> [[CGRect]] {
        var bands: [(top: Int, bottom: Int)] = [], bottom: Int?
        for y in stride(from: height - 1, through: height / 3, by: -1) {
            let hasKeys = !runs(y, longerThan: 5).isEmpty
            if hasKeys, bottom == nil { bottom = y }
            if !hasKeys, let end = bottom {
                let band = (top: y + 1, bottom: end)
                // The white in the corners of the screen, below the keyboard, is not a row.
                if (20...60).contains(Double(end - y) / scale), runs(line(band), longerThan: 15).count >= 3 { bands.append(band) }
                bottom = nil
                if bands.count == 4 { break }
            }
        }
        return bands.reversed().map { band in
            let line = line(band)
            return runs(line, longerThan: 15).map { run in
                // Near its left side a key is plain from top to bottom.
                let column = run.from + Int(6 * scale)
                var top = line, bottom = band.bottom
                while top > 0, isKey(column, top - 1) { top -= 1 }
                while bottom > line, !isKey(column, bottom) { bottom -= 1 }
                return CGRect(x: Double(run.from) / scale, y: Double(top) / scale, width: Double(run.to - run.from) / scale, height: Double(bottom + 1 - top) / scale)
            }
        }
    }
}
