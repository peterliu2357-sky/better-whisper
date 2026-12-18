import Foundation
import WisperCore

/// Reads what the app has written three times a second, on a thread of its own, and calls back on the
/// main thread when it is different from last time. The main thread belongs to the keys: with nothing
/// going on but typing, nothing from here runs on it.
final class StatusWatch: @unchecked Sendable {
    private struct News: Equatable {
        var status: DictationStatus
        var isListening: Bool
        var isOnScreen: Bool
        var resultIsWaiting: Bool
        var recordsKeyStrokes: Bool
    }

    private let timer: DispatchSourceTimer
    private let lock = NSLock()
    private var busy = false
    private var last: News?

    /// While busy it calls back every time: something is being waited for.
    var isBusy: Bool {
        get { lock.withLock { busy } }
        set { lock.withLock { busy = newValue } }
    }

    init(store: SharedStore, keyboard: UUID, changed: @escaping () -> Void) {
        timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "com.peterliu.wisper.status-watch", qos: .utility))
        timer.schedule(deadline: .now() + 0.3, repeating: 0.3, leeway: .milliseconds(50))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let status = store.status
            let isOnScreen = store.activeKeyboardID == keyboard
            let news = News(
                status: status,
                isListening: store.isAppListening(now: Date()),
                isOnScreen: isOnScreen,
                resultIsWaiting: isOnScreen && status.lastResult != nil && status.lastResult?.id != store.consumedResultID,
                recordsKeyStrokes: store.recordsKeyStrokes
            )
            guard news != self.last || news.resultIsWaiting || self.isBusy else { return }
            self.last = news
            DispatchQueue.main.async(execute: changed)
        }
        timer.resume()
    }

    func stop() { timer.cancel() }

    deinit { timer.cancel() }
}
