import UIKit

/// A keyboard that does nothing but type a letter wherever it is touched. It shows how soon any keyboard that is not
/// Apple's can take a touch after its process starts, for the end-to-end tests to hold BetterWisper's against.
/// It is never part of BetterWisper.
final class BareKeyboard: UIInputViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let all = UIControl()
        all.backgroundColor = .systemGray4
        all.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(all)
        NSLayoutConstraint.activate([
            all.topAnchor.constraint(equalTo: view.topAnchor), all.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            all.leadingAnchor.constraint(equalTo: view.leadingAnchor), all.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            all.heightAnchor.constraint(equalToConstant: 290),
        ])
        // As BetterWisper's keys: the letter comes when the finger lifts.
        all.addTarget(self, action: #selector(touched), for: .touchUpInside)
    }

    @objc private func touched() { textDocumentProxy.insertText("g") }
}
