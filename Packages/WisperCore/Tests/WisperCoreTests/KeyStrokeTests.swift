import Foundation
import Testing
@testable import WisperCore

@Suite struct KeyStrokeTests {
    private let store = SharedStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    private func stroke(_ key: String, grid: String? = nil) -> KeyStroke {
        KeyStroke(key: key, grid: grid ?? key, down: CGPoint(x: -12.34, y: 3), up: CGPoint(x: -10, y: 0), since: 0.1512, held: 0.062)
    }

    @Test func nothingIsKeptUntilTheUserAsksForIt() {
        #expect(!store.recordsKeyStrokes)
        store.add([stroke("a")])
        #expect(store.keyStrokeCount == 0)
        #expect(!FileManager.default.fileExists(atPath: store.url(SharedStore.File.keyStrokes).path))
        #expect(!store.diagnosticsText.contains("TYPING"))
    }

    @Test func aRecordedKeySaysWhereTheFingerWas() {
        store.recordsKeyStrokes = true
        store.add([stroke("n", grid: "b"), stroke("delete")])
        #expect(store.diagnosticsText.hasSuffix("n b -12.3,+3.0 -10.0,+0.0 151 62\ndelete = -12.3,+3.0 -10.0,+0.0 151 62\n"))
    }

    @Test func turnedOffWhileAKeyIsBeingWrittenNothingStays() {
        store.recordsKeyStrokes = true
        store.add([stroke("a")]) { store.recordsKeyStrokes = false }
        #expect(!FileManager.default.fileExists(atPath: store.url(SharedStore.File.keyStrokes).path))
        store.recordsKeyStrokes = true
        #expect(store.keyStrokeCount == 0)
    }

    @Test func theOldestKeysGoFirst() {
        store.recordsKeyStrokes = true
        store.add([stroke("first")])
        store.add((0..<SharedStore.mostKeyStrokes).map { _ in stroke("a") })
        #expect(store.keyStrokeCount == SharedStore.mostKeyStrokes)
        #expect(!store.diagnosticsText.contains("first"))
    }

    @Test func clearingAndTurningOffThrowThemAway() {
        store.recordsKeyStrokes = true
        store.add([stroke("a")])
        store.clearKeyStrokes()
        #expect(store.keyStrokeCount == 0 && store.recordsKeyStrokes)
        store.add([stroke("a")])
        store.recordsKeyStrokes = false
        store.recordsKeyStrokes = true
        #expect(store.keyStrokeCount == 0)
    }
}
