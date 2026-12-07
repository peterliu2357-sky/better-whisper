import SwiftUI
import UIKit
import WisperCore

final class KeyboardViewController: UIInputViewController {
    private let model = KeyboardModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        model.insertText = { [weak self] text in self?.textDocumentProxy.insertText(text) }
        model.openApp = { [weak self] in self?.openContainingApp() }
        model.deleteBackward = { [weak self] in self?.textDocumentProxy.deleteBackward() }
        model.textBeforeCursor = { [weak self] in self?.textDocumentProxy.documentContextBeforeInput }
        let haptic = UIImpactFeedbackGenerator(style: .light)
        model.tick = { haptic.impactOccurred() }

        let strip = KeyboardStripView(model: model) { [weak self] in self?.advanceToNextInputMode() }
        let host = UIHostingController(rootView: strip)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(host)
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            view.heightAnchor.constraint(equalToConstant: 64),
        ])
        host.didMove(toParent: self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        model.start(hasFullAccess: hasFullAccess)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        model.stop()
    }

    /// iOS gives keyboards no direct way to launch their app, and only the app may use the
    /// microphone. Dictation keyboards reach `UIApplication` through the responder chain instead.
    private func openContainingApp() {
        typealias OpenURL = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        var responder: UIResponder? = self
        while let current = responder {
            if current is UIApplication, current.responds(to: selector) {
                let open = unsafeBitCast(current.method(for: selector), to: OpenURL.self)
                open(current, selector, SharedConfig.recordURL as NSURL, NSDictionary(), nil)
                return
            }
            responder = current.next
        }
        extensionContext?.open(SharedConfig.recordURL)
    }
}
