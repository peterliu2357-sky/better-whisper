import UIKit
import WebKit

/// A keyboard may not open the microphone, but a web page inside it may ask for it: WebKit records in a
/// process of its own, under the microphone permission the app already has. The page here is never fetched
/// from anywhere; it only opens the microphone and hands the sound over as 16 kHz mono samples.
@MainActor
final class WebMic: NSObject, WKScriptMessageHandler, WKUIDelegate, WKNavigationDelegate {
    /// Has to sit in the keyboard's window: WebKit slows down pages that are not on screen.
    let view: WKWebView
    private var samples: [Float] = []
    private var rate: Double = 16_000
    private var heartbeat: Timer?
    private var pageIsLoaded = false
    private var startIsWanted = false
    private var askedAt = Date()
    private let madeAt = Date()
    private var patience: Task<Void, Never>?

    /// The loudness (RMS) of each piece of sound as it arrives.
    var onLevel: (Float) -> Void = { _ in }
    /// The page has the microphone; with how long that took.
    var onStarted: (TimeInterval) -> Void = { _ in }
    /// No recording, or it broke off.
    var onFailure: (String) -> Void = { _ in }
    var log: (String) -> Void = { _ in }

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.websiteDataStore = .nonPersistent()
        view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: configuration)
        super.init()
        configuration.userContentController.add(WeakHandler(self), name: "mic")
        view.uiDelegate = self
        view.navigationDelegate = self
        view.alpha = 0.01
        view.isUserInteractionEnabled = false
        view.isOpaque = false
        // The microphone is only given to a page from a secure origin. Nothing is loaded from this address.
        view.loadHTMLString(Self.page, baseURL: URL(string: "https://betterwisper.invalid/"))
    }

    func start() {
        samples.removeAll(keepingCapacity: true)
        askedAt = Date()
        startIsWanted = true
        // A page that never answers is not left to look like a recording.
        patience?.cancel()
        patience = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, let self else { return }
            self.log("web mic: no answer in 6 s, the page is loaded again")
            self.startIsWanted = false
            self.heartbeat?.invalidate()
            self.heartbeat = nil
            self.pageIsLoaded = false
            self.view.loadHTMLString(Self.page, baseURL: URL(string: "https://betterwisper.invalid/"))
            self.onFailure("the microphone did not answer")
        }
        guard pageIsLoaded else { log("web mic: start waits for the page"); return }
        begin()
    }

    private func begin() {
        startIsWanted = false
        view.evaluateJavaScript("void start()") { [weak self] _, error in
            if let error { self?.onFailure("page: \(error.localizedDescription)") }
        }
        heartbeat?.invalidate()
        // The page lets go of the microphone by itself when the keyboard stops telling it to go on,
        // so a keyboard that went away or hung cannot leave the microphone open.
        heartbeat = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.view.evaluateJavaScript("beat()", completionHandler: nil) }
        }
    }

    /// Lets go of the microphone and gives what was recorded, at 16 kHz.
    func stop() async -> [Float] {
        startIsWanted = false
        patience?.cancel()
        heartbeat?.invalidate()
        heartbeat = nil
        // Waits for the page, so the last piece of sound it had is in.
        if pageIsLoaded { _ = try? await view.evaluateJavaScript("stop('asked')") }
        let recorded = samples
        samples = []
        return rate == 16_000 ? recorded : Self.resample(recorded, from: rate)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let kind = body["k"] as? String else { return }
        switch kind {
        case "pcm":
            guard let text = body["d"] as? String, let data = Data(base64Encoded: text) else { return }
            let piece = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            samples.append(contentsOf: piece)
            let power = piece.reduce(Float(0)) { $0 + $1 * $1 }
            onLevel(piece.isEmpty ? 0 : (power / Float(piece.count)).squareRoot())
        case "started":
            patience?.cancel()
            rate = body["rate"] as? Double ?? 16_000
            let took = Date().timeIntervalSince(askedAt)
            log("web mic started after \(String(format: "%.2f", took)) s, \(Int(rate)) Hz, \(body["info"] as? String ?? "")")
            onStarted(took)
        case "stopped":
            log("web mic stopped: \(body["why"] as? String ?? "")")
            if body["why"] as? String != "asked" { onFailure(body["why"] as? String ?? "stopped") }
        case "error":
            patience?.cancel()
            heartbeat?.invalidate()
            heartbeat = nil
            onFailure(body["m"] as? String ?? "unknown")
        case "note":
            log("web mic page: \(body["m"] as? String ?? "")")
        default:
            break
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pageIsLoaded = true
        log("web mic: page ready \(String(format: "%.1f", Date().timeIntervalSince(madeAt))) s after it was made")
        if startIsWanted { begin() }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        log("web mic: page failed: \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        log("web mic: page failed to load: \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void) {
        decisionHandler(type == .microphone ? .grant : .deny)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        pageIsLoaded = false
        log("web mic: the page's process ended")
        onFailure("the recording page was ended by iOS")
        view.loadHTMLString(Self.page, baseURL: URL(string: "https://betterwisper.invalid/"))
    }

    private static func resample(_ input: [Float], from rate: Double) -> [Float] {
        guard rate > 0, !input.isEmpty else { return input }
        let step = rate / 16_000
        let count = Int(Double(input.count) / step)
        // Averages each stretch that becomes one sample, which also keeps what is above 8 kHz from folding down.
        return (0..<count).map { index in
            let from = Int(Double(index) * step), to = min(input.count, max(from + 1, Int(Double(index + 1) * step)))
            return input[from..<to].reduce(0, +) / Float(to - from)
        }
    }

    private static let page = """
    <!doctype html><html><body><script>
    let ctx, stream, node, source, lastBeat = 0, watchdog, turn = 0;
    const post = m => webkit.messageHandlers.mic.postMessage(m);
    function b64(f) {
      const u = new Uint8Array(f.buffer, f.byteOffset, f.byteLength); let s = '';
      for (let i = 0; i < u.length; i += 0x8000) s += String.fromCharCode.apply(null, u.subarray(i, i + 0x8000));
      return btoa(s);
    }
    async function start() {
      // A stop that comes while the microphone is still being opened ends this start: `turn` has moved on.
      if (stream) stop('started again');
      const mine = ++turn;
      try {
        if (!navigator.mediaDevices) throw new Error('no mediaDevices (not a secure page?)');
        // Says what the sound is for before asking, so iOS does not have to guess and switch twice.
        try { if (navigator.audioSession) navigator.audioSession.type = 'play-and-record'; } catch (e) {}
        const got = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false, channelCount: 1 } });
        if (mine !== turn) { got.getTracks().forEach(t => t.stop()); return; }
        stream = got;
        try { ctx = new AudioContext({ sampleRate: 16000 }); } catch (e) { ctx = new AudioContext(); }
        await ctx.resume();
        if (mine !== turn) { stop('overtaken'); return; }
        source = ctx.createMediaStreamSource(stream);
        node = ctx.createScriptProcessor(2048, 1, 1);
        node.onaudioprocess = e => post({ k: 'pcm', d: b64(new Float32Array(e.inputBuffer.getChannelData(0))) });
        const mute = ctx.createGain(); mute.gain.value = 0;
        source.connect(node); node.connect(mute); mute.connect(ctx.destination);
        lastBeat = performance.now();
        watchdog = setInterval(() => { if (performance.now() - lastBeat > 3000) stop('no heartbeat'); }, 500);
        const track = stream.getAudioTracks()[0];
        track.onended = () => stop('track ended');
        post({ k: 'started', rate: ctx.sampleRate, info: ctx.state + ' ' + JSON.stringify(track.getSettings()) });
      } catch (e) { if (mine !== turn) return; post({ k: 'error', m: String(e && e.name) + ': ' + String(e && e.message) }); }
    }
    function stop(why) {
      turn++;
      if (!stream) { try { if (navigator.audioSession) navigator.audioSession.type = 'auto'; } catch (e) {} return 'idle'; }
      clearInterval(watchdog);
      try { node.disconnect(); source.disconnect(); } catch (e) {}
      stream.getTracks().forEach(t => { t.onended = null; t.stop(); });
      stream = null;
      if (ctx) { ctx.close(); ctx = null; }
      try { if (navigator.audioSession) navigator.audioSession.type = 'auto'; } catch (e) {}
      post({ k: 'stopped', why });
      return 'stopped';
    }
    function beat() { lastBeat = performance.now(); }
    addEventListener('pagehide', () => stop('page hidden'));
    </script></body></html>
    """
}

/// The page's message channel keeps what it is given, and the recorder keeps the page.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    private weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}
