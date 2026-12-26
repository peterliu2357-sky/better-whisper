import Combine
import SwiftUI
import UIKit
import WisperCore

/// The keyboard's own view. iOS only plays the key click for an input view that asks for it.
final class KeyboardInputView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}

final class KeyboardViewController: UIInputViewController {
    private let model = KeyboardModel()
    private let keys = KeysView()
    /// On the screen, and done coming up.
    private var hasAppeared = false
    private var heightConstraint: NSLayoutConstraint?
    private var keysHeightConstraint: NSLayoutConstraint?
    private var watching: Set<AnyCancellable> = []
    private var keysAreShown = false
    private var returnCheck: DispatchWorkItem?
    private static let barHeight: CGFloat = 64

    override func loadView() {
        let view = KeyboardInputView(frame: .zero, inputViewStyle: .keyboard)
        view.allowsSelfSizing = true
        inputView = view
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        model.insertText = { [weak self] text in
            TypingProbe.measure("insert") { self?.textDocumentProxy.insertText(text) }
            self?.keyboardEdited(inserted: text)
        }
        model.openApp = { [weak self] in self?.openContainingApp() }
        model.deleteBackward = { [weak self] in
            self?.textDocumentProxy.deleteBackward()
            self?.keyboardEdited(inserted: nil)
        }
        model.textBeforeCursor = { [weak self] in TypingProbe.measure("context") { self?.textDocumentProxy.documentContextBeforeInput } }
        model.textAfterCursor = { [weak self] in self?.textDocumentProxy.documentContextAfterInput }
        model.fieldHasText = { [weak self] in self?.textDocumentProxy.hasText ?? false }
        model.moveCursor = { [weak self] offset in self?.textDocumentProxy.adjustTextPosition(byCharacterOffset: offset) }
        // The usual margins beside the text. On the closed iPhone Duo held upright the camera takes a strip as well.
        model.lineWidth = { [weak self] in
            let screen = (self?.view.window?.screen ?? UIScreen.main).bounds.size
            return screen.width < screen.height && screen.width < 500 && screen.height < 720 ? screen.width - 100 : screen.width - 40
        }
        let usual = UIFont.systemFont(ofSize: 17)
        var widths: [Character: Double] = [:]
        model.characterWidth = { character in
            if let known = widths[character] { return known }
            let width = (String(character) as NSString).size(withAttributes: [.font: usual]).width
            widths[character] = width
            return width
        }
        let haptic = UIImpactFeedbackGenerator(style: .light)
        model.tick = { haptic.impactOccurred() }

        let strip = KeyboardStripView(model: model) { [weak self] in self?.advanceToNextInputMode() }
        let host = UIHostingController(rootView: strip)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(host)
        view.addSubview(host.view)
        keys.translatesAutoresizingMaskIntoConstraints = false
        keys.isHidden = true
        view.addSubview(keys)
        let height = view.heightAnchor.constraint(equalToConstant: Self.barHeight)
        // iOS adds its own height for a moment while the keyboard comes up; ours gives way instead of fighting it.
        height.priority = .init(999)
        let keysHeight = keys.heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.heightAnchor.constraint(equalToConstant: Self.barHeight),
            keys.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keys.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keys.topAnchor.constraint(equalTo: host.view.bottomAnchor),
            keysHeight,
            height,
        ])
        heightConstraint = height
        keysHeightConstraint = keysHeight
        host.didMove(toParent: self)

        keys.onKeyDown = { UIDevice.current.playInputClick() }
        keys.onDeleteUp = { [weak self] in
            self?.model.deleteReleased()
            // The field reports its new text a moment after the last delete.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self?.model.fieldChanged() }
        }
        model.expansionChanged = { [weak self] expanded in self?.showKeys(expanded) }
        connect(keys, to: model).store(in: &watching)
        model.correctorIsNeeded = { [weak self] in self?.finishPreparing() }
    }

    /// The keyboard grows by the keys, or shrinks back to the bar.
    private func showKeys(_ expanded: Bool) {
        keysAreShown = expanded
        let keysHeight = expanded ? KeysView.height(screen: (view.window?.screen ?? UIScreen.main).bounds.size) : 0
        guard keysHeightConstraint?.constant != keysHeight || keys.isHidden == expanded else { return }
        if expanded { keys.isHidden = false }
        keysHeightConstraint?.constant = keysHeight
        heightConstraint?.constant = Self.barHeight + keysHeight
        // Only a keyboard that is there slides open or shut. While it comes up it has its height at once: until a slide
        // is over, iOS sends no touches to the keys that are not yet in their place, and people type before that.
        guard view.window != nil, hasAppeared else {
            keys.isHidden = !expanded
            return
        }
        // An animated view takes no touches unless it is told to, and people type before the keyboard is all there.
        UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .curveEaseInOut, .allowUserInteraction]) {
            self.view.superview?.layoutIfNeeded()
            self.view.layoutIfNeeded()
        } completion: { _ in
            self.keys.isHidden = !self.keysAreShown
            self.prepareKeys()
        }
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        // Turning the phone changes how tall the keys are.
        if keysAreShown { showKeys(true) }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        model.start(hasFullAccess: hasFullAccess)
        prepareLab()
        // Not the return key yet: a keyboard that iOS brings back while its host returns to the front
        // can appear before the field is attached, and asking the field then crashed the keyboard.
        // iOS calls textDidChange once the field is there.
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        hasAppeared = true
        // iOS holds back touches near the edges of the screen for its own gestures, and a lift until no tap or
        // pan can come of it. On a keyboard that is a wait for every key out there, and letters out of order.
        for recognizer in view.window?.gestureRecognizers ?? [] {
            recognizer.delaysTouchesBegan = false
            recognizer.delaysTouchesEnded = false
        }
        // The other layers are made while nobody is typing yet.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.prepareKeys() }
    }

    /// Only for a user who has the keys open: the bar alone should stay as light as it is.
    private func prepareKeys() {
        guard keysAreShown else { return }
        guard !keysArePrepared else { return TypingProbe.measure("endings") { readLanguages() } }
        keysArePrepared = true
        // The words the user typed again after a correction. They stay in the keyboard's own storage on this iPhone.
        // Opening that storage is the longest wait of all, and it does not have to be on the thread the keys are on.
        // (Not the name of the first build with corrections, which kept words it should not have.)
        let name = "words-kept-as-typed"
        model.wordsWereKept = { UserDefaults.standard.set(Array($0.sorted().prefix(2000)), forKey: name) }
        DispatchQueue.global(qos: .userInitiated).async {
            let kept = Set(UserDefaults.standard.stringArray(forKey: name) ?? [])
            DispatchQueue.main.async { [weak self] in self?.keptWords = kept }
        }
        var dictionary: Corrector.Words?
        preparations = [
            { [weak self] in self?.readLanguages() },
            { [weak self] in self?.keys.prepareLayer(.letters) },
            { [weak self] in self?.keys.prepareLayer(.numbers) },
            { [weak self] in self?.keys.prepareLayer(.symbols) },
            // The dictionary takes a moment to open, and a moment more for each thing it is asked the first time.
            { dictionary = phoneDictionary() },
            { _ = dictionary?.has("keyboard") },
            { _ = dictionary?.has("keyboadr") },
            { _ = dictionary?.offers("keyboadr") },
            { [weak self] in
                guard let self, let dictionary else { return }
                var corrector = Corrector(words: dictionary)
                corrector.kept = self.keptWords ?? Set(UserDefaults.standard.stringArray(forKey: name) ?? [])
                self.model.corrector = corrector
                // The user's own text replacements, and the names in their contacts.
                self.requestSupplementaryLexicon { [weak self] lexicon in
                    let entries = Dictionary(lexicon.entries.map { ($0.userInput.lowercased(), $0.documentText) }) { first, _ in first }
                    DispatchQueue.main.async { self?.model.corrector?.lexicon = entries }
                }
            },
        ]
        // Not the first step at once: iOS has work of its own where the keyboard has just appeared, and a key would wait for both.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in self?.prepareMore() }
    }

    /// The user's other keyboards say which endings of web addresses to offer.
    private func readLanguages() {
        // BetterWisper is one of the user's keyboards too, and says nothing about the addresses they type.
        let attributes = (Bundle.main.infoDictionary?["NSExtension"] as? [String: Any])?["NSExtensionAttributes"] as? [String: Any]
        let languages = WebEndings.languages(ofKeyboards: UITextInputMode.activeInputModes.compactMap(\.primaryLanguage), own: attributes?["PrimaryLanguage"] as? String)
        keys.endings = WebEndings(region: Locale.current.region?.identifier, languages: languages)
    }

    private var keysArePrepared = false
    private var keptWords: Set<String>?
    /// What is left to make ready, in order. Each step is short, and touches are let in between two of them:
    /// all at once they held a key back for a twentieth of a second and more.
    private var preparations: [() -> Void] = []

    private func prepareMore() {
        guard !preparations.isEmpty else { return }
        TypingProbe.measure("prepare") { preparations.removeFirst()() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in self?.prepareMore() }
    }

    /// A word may end before all of it is done, or has begun. It is corrected all the same.
    private func finishPreparing() {
        prepareKeys()
        while !preparations.isEmpty { preparations.removeFirst()() }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        TypingProbe.measure("readField") { readField() }
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        readField()
    }

    /// The field says what its return key means and whether it is off while the field is empty,
    /// where it wants capitals, and whether it is for numbers.
    private func readField() {
        let proxy = textDocumentProxy
        switch proxy.autocapitalizationType ?? .sentences {
        case .none: model.capitalization = .none
        case .words: model.capitalization = .words
        case .allCharacters: model.capitalization = .allCharacters
        default: model.capitalization = .sentences
        }
        model.fieldHoldsSecrets = SecretField.isOne(content: proxy.textContentType ?? nil, keyboard: proxy.keyboardType, isSecure: proxy.isSecureTextEntry)
        switch proxy.keyboardType ?? .default {
        case .numberPad, .decimalPad, .phonePad, .numbersAndPunctuation, .asciiCapableNumberPad: model.fieldWantsNumbers = true
        default: model.fieldWantsNumbers = false
        }
        switch proxy.keyboardType ?? .default {
        case .default, .twitter, .webSearch: model.fieldIsProse = proxy.autocorrectionType != .no
        default: model.fieldIsProse = false
        }
        model.fieldKeys = switch proxy.keyboardType ?? .default {
        case .URL: .webAddress
        case .emailAddress: .email
        case .twitter: .posts
        case .webSearch: .webSearch
        default: .plain
        }
        // A field that says nothing gets them, unless it is for addresses, code or numbers.
        let isPlain = switch proxy.keyboardType ?? .default {
        case .default, .numbersAndPunctuation, .twitter, .webSearch: true
        default: false
        }
        model.punctuation = SmartPunctuation(quotes: proxy.smartQuotesType.map { $0 == .yes || $0 == .default && isPlain } ?? isPlain,
                                             dashes: proxy.smartDashesType.map { $0 == .yes || $0 == .default && isPlain } ?? isPlain)
        model.fieldTidiesUp = proxy.smartInsertDeleteType != .no
        let key: ReturnKey
        switch proxy.returnKeyType ?? .default {
        case .search, .google, .yahoo: key = .search
        case .go, .route: key = .go
        case .send: key = .send
        case .done: key = .done
        case .next, .continue: key = .next
        case .join: key = .join
        default: key = .newline
        }
        if model.returnKey != key { model.returnKey = key }
        readReturnIsEnabled()
        model.fieldChanged()
    }

    /// The keyboard records and transcribes by itself. Reaching the microphone needs Full Access.
    private func prepareLab() {
        guard hasFullAccess else { return }
        model.prepareLocal = { [weak self] in
            guard let self else { return }
            let lab = LabDictation.shared
            // The page that records lives in the view that is on the screen.
            if lab.mic.view.superview !== self.view { self.view.addSubview(lab.mic.view) }
            if self.model.local == nil { self.model.local = lab }
            lab.warmUp()
        }
        // The keys come first: a keyboard that has just come up types before it gets ready to listen.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.model.prepareLocal?() }
    }

    /// A field can ask for a return key that is off while it is empty.
    private func readReturnIsEnabled() {
        let proxy = textDocumentProxy
        let enabled = !(proxy.enablesReturnKeyAutomatically ?? false) || proxy.hasText
        if model.returnIsEnabled != enabled { model.returnIsEnabled = enabled }
    }

    /// The keyboard itself typed or deleted. Not every field reports that back (the message fields of
    /// some chat apps never call `textDidChange`), so the return key is brought up to date here.
    private func keyboardEdited(inserted: String?) {
        if let inserted, inserted != "\n", !inserted.isEmpty {
            // Text went in, so the field is not empty, whatever it says at this instant.
            // Should that ever be wrong, a return key that is on does no harm; one that is off blocks the user.
            if !model.returnIsEnabled { model.returnIsEnabled = true }
            return
        }
        // After a delete or a return the field may be empty now. It may also need a moment to know.
        // A field that reports nothing keeps saying what it said last, so there the key stays on.
        readReturnIsEnabled()
        returnCheck?.cancel()
        let check = DispatchWorkItem { [weak self] in self?.readReturnIsEnabled() }
        returnCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: check)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        hasAppeared = false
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
