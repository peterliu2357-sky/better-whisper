import Foundation
import WisperCore

/// Keeps the keys the user has chosen to have recorded, and writes them a moment after the typing stops, on a
/// thread of its own: the recording must not change what it records.
final class StrokeRecorder {
    private let store: SharedStore
    private let queue = DispatchQueue(label: "com.peterliu.wisper.strokes", qos: .utility)
    private var waiting: [KeyStroke] = []
    private var due: DispatchWorkItem?

    init(store: SharedStore) { self.store = store }

    func add(_ stroke: KeyStroke) {
        waiting.append(stroke)
        due?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.write() }
        due = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    func write() {
        due?.cancel()
        due = nil
        let strokes = waiting
        waiting = []
        guard !strokes.isEmpty else { return }
        queue.async { [store] in store.add(strokes) }
    }
}
