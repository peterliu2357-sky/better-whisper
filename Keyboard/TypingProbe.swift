import Foundation
import QuartzCore
import WisperCore

/// How long typing takes inside the keyboard, for the tests to read. Debug builds only: in a release
/// build every call here is empty.
enum TypingProbe {
    #if DEBUG
    private static var lines: [String] = []
    private static var flush: DispatchWorkItem?
    private static var link: CADisplayLink?
    private static let ticker = Ticker()

    private final class Ticker: NSObject {
        var last: CFTimeInterval = 0
        @objc func tick(_ link: CADisplayLink) {
            let now = CACurrentMediaTime()
            // The main thread did not come round for this long.
            if last > 0, now - last > 0.025 { TypingProbe.add("stall", "main", now - last, 0) }
            last = now
        }
    }

    static func now() -> CFTimeInterval { CACurrentMediaTime() }

    /// `waited`: from the finger to this code. `took`: this code itself. Both in seconds.
    static func add(_ kind: String, _ name: String, _ waited: CFTimeInterval, _ took: CFTimeInterval) {
        lines.append(String(format: "%.4f %@ %@ %.2f %.2f", CACurrentMediaTime(), kind, name, waited * 1000, took * 1000))
        // Only typing is worth keeping; what happens on its own in between is written along with it.
        guard ["down", "type", "cancelled"].contains(kind) else {
            if flush == nil, lines.count > 50 { lines.removeFirst(25) }
            return
        }
        if link == nil {
            ticker.last = 0
            link = CADisplayLink(target: ticker, selector: #selector(Ticker.tick))
            link?.add(to: .main, forMode: .common)
        }
        flush?.cancel()
        let work = DispatchWorkItem { write() }
        flush = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    static func measure<T>(_ kind: String, _ name: String = "-", _ body: () -> T) -> T {
        let start = now()
        defer { add(kind, name, 0, now() - start) }
        return body()
    }

    private static func write() {
        link?.invalidate()
        link = nil
        flush = nil
        guard let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedConfig.appGroup) else { return }
        let url = group.appendingPathComponent("Dictation/typing-probe.log")
        let text = Data((lines.joined(separator: "\n") + "\n").utf8)
        lines = []
        if let handle = try? FileHandle(forWritingTo: url) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: text)
            try? handle.close()
        } else {
            try? text.write(to: url)
        }
    }
    #else
    @inline(__always) static func now() -> CFTimeInterval { 0 }
    @inline(__always) static func add(_ kind: String, _ name: String, _ waited: CFTimeInterval, _ took: CFTimeInterval) {}
    @inline(__always) static func measure<T>(_ kind: String, _ name: String = "-", _ body: () -> T) -> T { body() }
    #endif
}
