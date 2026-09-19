import UIKit
import SwiftUI

/// Keeps the existing storyboard segue while sharing the same material chat used
/// by AP decks, test reviews, and saved documents.
class AskQuestionsViewController: UIViewController {
    @IBOutlet weak var cancelButton: UIButton!
    var studyMaterial = ""
    var studyTopic = ""

    override func viewDidLoad() {
        super.viewDidLoad()
        view.subviews.forEach { $0.removeFromSuperview() }
        let topic = studyTopic.trimmingCharacters(in: .whitespacesAndNewlines)
        let context = StudyMaterialContext(
            id: UUID().uuidString,
            title: topic.isEmpty ? "Study questions" : topic,
            body: studyMaterial.isEmpty
                ? "The student is studying \(topic.isEmpty ? "a topic they will describe" : topic). No generated document has been attached yet. Ask what they want to work on."
                : studyMaterial,
            sourceLabel: studyMaterial.isEmpty ? "Topic chat · no document attached" : "Generated study material"
        )
        let host = UIHostingController(rootView: MaterialChatView(context: context, onClose: { [weak self] in
            self?.dismiss(animated: true)
        }))
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        host.didMove(toParent: self)
    }

    @IBAction func cancelOnTap(_ sender: Any) { dismiss(animated: true) }
}
