import Foundation
import UIKit

public class Indicator {
    public static let sharedInstance = Indicator()
    var label = UILabel()
    // Preserve the title API used by the existing generation screens.
    var alert = UIAlertController(title: "Loading...", message: nil, preferredStyle: .alert)
    private var loadingView: UIView?

    func showIndicator() {
        DispatchQueue.main.async {
            guard self.loadingView == nil, let window = UIWindow.key else { return }
            let overlay = UIView(frame: window.bounds)
            overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            overlay.backgroundColor = UIColor.black.withAlphaComponent(0.28)
            overlay.accessibilityViewIsModal = true

            let card = UIView()
            card.translatesAutoresizingMaskIntoConstraints = false
            card.backgroundColor = .secondarySystemBackground
            card.layer.cornerRadius = 22
            let spinner = UIActivityIndicatorView(style: .large)
            spinner.translatesAutoresizingMaskIntoConstraints = false
            spinner.startAnimating()
            self.label.translatesAutoresizingMaskIntoConstraints = false
            self.label.text = self.alert.title ?? "Loading..."
            self.label.font = .preferredFont(forTextStyle: .headline)
            self.label.adjustsFontForContentSizeCategory = true
            self.label.textAlignment = .center
            self.label.numberOfLines = 0
            card.addSubview(spinner)
            card.addSubview(self.label)
            overlay.addSubview(card)
            window.addSubview(overlay)
            NSLayoutConstraint.activate([
                card.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
                card.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
                card.widthAnchor.constraint(equalToConstant: 270),
                spinner.topAnchor.constraint(equalTo: card.topAnchor, constant: 28),
                spinner.centerXAnchor.constraint(equalTo: card.centerXAnchor),
                self.label.topAnchor.constraint(equalTo: spinner.bottomAnchor, constant: 18),
                self.label.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
                self.label.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
                self.label.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -28)
            ])
            self.loadingView = overlay
        }
    }

    func hideIndicator(completion: (() -> Void)?) {
        DispatchQueue.main.async {
            self.loadingView?.removeFromSuperview()
            self.loadingView = nil
            // Always complete, including when loading was hidden before a window
            // existed. Presenting/dismissing an unattached alert could drop this callback.
            completion?()
        }
    }
}
