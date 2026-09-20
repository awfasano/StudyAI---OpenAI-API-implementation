import UIKit

final class PayWallDescriptionView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        AIcademyTheme.styleSurface(self)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        let title = label("Keep your study momentum", style: .headline)
        title.accessibilityTraits.insert(.header)
        stack.addArrangedSubview(title)
        for text in [
            "More sessions for guides, flashcards, and practice quizzes from your material.",
            "More room for Carlisle conversations, written-response feedback, and grammar help."
        ] {
            stack.addArrangedSubview(label(text, style: .body))
        }
        let allowance = label("Premium removes the daily session-count limit. A daily AI allowance of 1,000,000 tokens applies and resets at midnight UTC. Tokens measure AI processing of text and images; longer requests and photos use more of the allowance.", style: .footnote)
        allowance.accessibilityIdentifier = "paywall.allowance"
        stack.addArrangedSubview(allowance)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -20)
        ])
    }

    private func label(_ text: String, style: UIFont.TextStyle) -> UILabel {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = AIcademyTheme.ink
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        return label
    }

    required init?(coder: NSCoder) { fatalError("Use init(frame:)") }
}
