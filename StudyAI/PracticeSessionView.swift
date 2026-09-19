import SwiftUI
import CryptoKit

struct StudyPracticeCard: Identifiable, Codable, Equatable {
    let id: String
    let question: String
    let answer: String

    static let biologySample: [StudyPracticeCard] = [
        StudyPracticeCard(
            id: "cell-unit",
            question: "What is the basic unit of life?",
            answer: "The cell. A cell is the smallest unit that can carry out the processes necessary for life."
        ),
        StudyPracticeCard(
            id: "cell-membrane",
            question: "What does the cell membrane do?",
            answer: "It separates the cell from its surroundings and selectively controls which substances enter and leave."
        ),
        StudyPracticeCard(
            id: "nucleus",
            question: "What is the role of the nucleus in a eukaryotic cell?",
            answer: "It contains most of the cell’s DNA. That DNA holds instructions used to build proteins and regulate cell activities."
        ),
        StudyPracticeCard(
            id: "ribosomes",
            question: "Which structures build proteins?",
            answer: "Ribosomes. They read instructions carried by messenger RNA and join amino acids into proteins."
        ),
        StudyPracticeCard(
            id: "mitochondria",
            question: "How do mitochondria help a cell use energy?",
            answer: "They produce most of the ATP during aerobic cellular respiration. ATP supplies energy for many cell processes."
        ),
        StudyPracticeCard(
            id: "chloroplasts",
            question: "Where does photosynthesis happen in plant cells?",
            answer: "In chloroplasts. They capture light energy to help make sugars from carbon dioxide and water, releasing oxygen."
        ),
        StudyPracticeCard(
            id: "cell-wall",
            question: "Which outer structure supports plant cells but is absent from animal cells?",
            answer: "The cell wall. In plants, it is made mainly of cellulose and sits outside the cell membrane."
        ),
        StudyPracticeCard(
            id: "prokaryotes",
            question: "How does the location of DNA differ in prokaryotic and eukaryotic cells?",
            answer: "Prokaryotic cells have no membrane-bound nucleus; their DNA is in the cytoplasm. Eukaryotic cells keep most of their DNA inside a nucleus."
        )
    ]
}

/// One self-rated practice round. Retrying starts a new round containing only
/// that round's missed cards, so the count and progress always share a denominator.
struct StudyPracticeSession: Codable, Equatable {
    enum Rating: String, Codable {
        case reviewAgain
        case gotIt
    }

    private let originalCards: [StudyPracticeCard]
    private(set) var cards: [StudyPracticeCard]
    private(set) var currentIndex = 0
    private(set) var rememberedCount = 0
    private(set) var missedCards: [StudyPracticeCard] = []
    private(set) var isAnswerRevealed = false
    private(set) var roundNumber = 1

    init(cards: [StudyPracticeCard] = StudyPracticeCard.biologySample) {
        originalCards = cards
        self.cards = cards
    }

    var currentCard: StudyPracticeCard? {
        cards.indices.contains(currentIndex) ? cards[currentIndex] : nil
    }

    var isComplete: Bool { currentIndex >= cards.count }
    var reviewedCount: Int { currentIndex }
    var progress: Double {
        cards.isEmpty ? 1 : Double(reviewedCount) / Double(cards.count)
    }

    mutating func revealAnswer() {
        guard currentCard != nil else { return }
        isAnswerRevealed = true
    }

    /// The card ID also prevents a queued double tap from rating the next card.
    mutating func rate(_ rating: Rating, for cardID: String) {
        guard isAnswerRevealed, let card = currentCard, card.id == cardID else { return }
        switch rating {
        case .reviewAgain:
            missedCards.append(card)
        case .gotIt:
            rememberedCount += 1
        }
        currentIndex += 1
        isAnswerRevealed = false
    }

    mutating func retryMissedCards() {
        guard isComplete, !missedCards.isEmpty else { return }
        cards = missedCards
        roundNumber += 1
        resetRound()
    }

    mutating func restart() {
        cards = originalCards
        roundNumber = 1
        resetRound()
    }

    private mutating func resetRound() {
        currentIndex = 0
        rememberedCount = 0
        missedCards = []
        isAnswerRevealed = false
    }

    static func checkpointID(cards: [StudyPracticeCard], title: String) -> String {
        struct DeckIdentity: Encodable { let title: String; let cards: [StudyPracticeCard] }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        // These string-only values always encode successfully.
        let data = (try? encoder.encode(DeckIdentity(title: title, cards: cards))) ?? Data()
        return "flashcards-" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func checkpoint(title: String) -> StudyPracticeCheckpoint {
        StudyPracticeCheckpoint(deckID: Self.checkpointID(cards: originalCards, title: title),
            cardIDs: cards.map(\.id), currentIndex: currentIndex, rememberedCount: rememberedCount,
            missedIDs: missedCards.map(\.id), isAnswerRevealed: isAnswerRevealed, roundNumber: roundNumber)
    }

    static func restore(_ checkpoint: StudyPracticeCheckpoint, cards expected: [StudyPracticeCard], title: String) -> StudyPracticeSession? {
        guard checkpoint.schemaVersion == 1, checkpoint.deckID == checkpointID(cards: expected, title: title),
              expected.count <= 500, Set(expected.map(\.id)).count == expected.count else { return nil }
        let byID = Dictionary(uniqueKeysWithValues: expected.map { ($0.id, $0) })
        var restored = StudyPracticeSession(cards: expected)
        restored.cards = checkpoint.cardIDs.compactMap { byID[$0] }
        restored.missedCards = checkpoint.missedIDs.compactMap { byID[$0] }
        guard restored.cards.count == checkpoint.cardIDs.count, restored.missedCards.count == checkpoint.missedIDs.count else { return nil }
        restored.currentIndex = checkpoint.currentIndex
        restored.rememberedCount = checkpoint.rememberedCount
        restored.isAnswerRevealed = checkpoint.isAnswerRevealed
        restored.roundNumber = checkpoint.roundNumber
        return restored.isValid(originalCards: expected) ? restored : nil
    }

    /// Check persisted state before it reaches progress geometry, array lookup,
    /// or rating controls. A review round is an ordered subset of the deck.
    func isValid(originalCards expected: [StudyPracticeCard]) -> Bool {
        guard originalCards == expected, originalCards.count <= 500,
              Set(originalCards.map(\.id)).count == originalCards.count,
              originalCards.allSatisfy({ !$0.id.isEmpty && $0.id.count <= 200 && !$0.question.isEmpty && !$0.answer.isEmpty
                  && $0.question.utf8.count <= 16_000 && $0.answer.utf8.count <= 40_000 }),
              (1...1_000_000).contains(roundNumber), currentIndex >= 0, currentIndex <= cards.count,
              rememberedCount >= 0, rememberedCount <= currentIndex,
              missedCards.count == currentIndex - rememberedCount,
              !isAnswerRevealed || currentIndex < cards.count,
              roundNumber != 1 || cards == originalCards,
              roundNumber == 1 || !cards.isEmpty else { return false }
        func orderedSubset(_ subset: [StudyPracticeCard], of collection: [StudyPracticeCard]) -> Bool {
            var lastIndex = -1
            for card in subset {
                guard let index = collection.firstIndex(of: card), index > lastIndex else { return false }
                lastIndex = index
            }
            return true
        }
        return orderedSubset(cards, of: originalCards) && orderedSubset(missedCards, of: Array(cards.prefix(currentIndex)))
    }
}

/// Compact checkpoints reuse the current deck's content; remote state cannot
/// substitute an answer or inflate the deck with copied card text.
struct StudyPracticeCheckpoint: Codable, Equatable {
    var schemaVersion = 1
    let deckID: String
    let cardIDs: [String]
    let currentIndex: Int
    let rememberedCount: Int
    let missedIDs: [String]
    let isAnswerRevealed: Bool
    let roundNumber: Int
}

/// Present as a sheet or fullScreenCover; this view owns its navigation and close control.
@MainActor struct StudyPracticeSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var session: StudyPracticeSession
    @State private var chat: StudyMaterialContext?
    @ObservedObject private var progressStore: StudyProgressStore
    @State private var hasInteracted = false
    @State private var checkpointSaveFailed = false
    private let accountRevision: Int
    private let originalCards: [StudyPracticeCard]
    private let checkpointID: String
    private let title: String
    private let subtitle: String
    private let usesDetailedCards: Bool

    init(cards: [StudyPracticeCard] = StudyPracticeCard.biologySample, title: String = "Biology sample", subtitle: String = "Cell biology · available offline", progress: StudyProgressStore? = nil) {
        let store = progress ?? StudyProgressStore.shared
        _progressStore = ObservedObject(wrappedValue: store)
        accountRevision = store.accountRevision
        originalCards = cards
        checkpointID = StudyPracticeSession.checkpointID(cards: cards, title: title)
        let saved = store.checkpoint(id: checkpointID, as: StudyPracticeCheckpoint.self)
        _session = State(initialValue: saved.flatMap { StudyPracticeSession.restore($0, cards: cards, title: title) } ?? StudyPracticeSession(cards: cards))
        self.title = title
        self.subtitle = subtitle
        usesDetailedCards = cards.contains { $0.question.count > 140 || $0.answer.count > 300 }
    }
    @AccessibilityFocusState private var accessibilityFocus: FocusTarget?

    private enum FocusTarget: Hashable { case card, summary }
    private let ink = Color(red: 20 / 255, green: 45 / 255, blue: 54 / 255)
    private let teal = Color(red: 18 / 255, green: 104 / 255, blue: 101 / 255)
    private let violet = Color(red: 90 / 255, green: 66 / 255, blue: 151 / 255)
    private let lavender = Color(red: 237 / 255, green: 230 / 255, blue: 255 / 255)
    private let mint = Color(red: 217 / 255, green: 244 / 255, blue: 233 / 255)
    private let coral = Color(red: 255 / 255, green: 221 / 255, blue: 208 / 255)
    private let paper = Color(red: 251 / 255, green: 249 / 255, blue: 255 / 255)

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    if checkpointSaveFailed {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("This round couldn't be saved. Try again before closing to keep your place.").font(.footnote)
                            Button("Retry saving") { saveProgress() }.frame(minHeight: 44)
                        }.accessibilityIdentifier("practice.saveError")
                    }
                    if session.isComplete {
                        completionContent
                    } else if let card = session.currentCard {
                        roundHeader
                        practiceCard(card)
                        practiceControls(card)
                        HStack(spacing: 6) {
                            Image(systemName: "rectangle.stack")
                            Text(subtitle)
                        }
                        .font(.system(.footnote, design: .rounded))
                        .foregroundColor(ink.opacity(0.7))
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(24)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .background(paper.ignoresSafeArea())
            .foregroundColor(ink)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(.body, design: .rounded).weight(.bold))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Close practice session")
                    .accessibilityIdentifier("practice.close")
                }
            }
        }
        .navigationViewStyle(.stack)
        .sheet(item: $chat) { MaterialChatView(context: $0) }
        .tint(teal)
        .onAppear { restoreArrivingCheckpoint() }
        .onChange(of: progressStore.checkpointRevision) { _ in restoreArrivingCheckpoint() }
        .onChange(of: progressStore.accountRevision) { _ in
            session = StudyPracticeSession(cards: [])
            chat = nil
            dismiss()
        }
        .onChange(of: session.currentIndex) { _ in
            accessibilityFocus = session.isComplete ? .summary : .card
        }
        .onChange(of: session.roundNumber) { _ in
            accessibilityFocus = .card
        }
    }

    private var roundHeader: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .firstTextBaseline) {
                Text(session.roundNumber == 1 ? "RECALL ROUND" : "REVIEW ROUND \(session.roundNumber)")
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .tracking(0.8)
                    .foregroundColor(violet)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(lavender, in: Capsule())
                Spacer(minLength: 12)
                Text("\(session.currentIndex + 1) of \(session.cards.count)")
                    .font(.system(.subheadline, design: .rounded).monospacedDigit().weight(.bold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(coral, in: Capsule())
                    .accessibilityLabel("Card \(session.currentIndex + 1) of \(session.cards.count)")
            }

            Text(session.roundNumber == 1 ? (usesDetailedCards ? "Make it make sense." : "Small steps.\nStronger recall.") : "Give these another look.")
                .font(.system(usesDetailedCards ? .title2 : .largeTitle, design: .rounded).weight(.heavy))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(lavender)
                    Capsule()
                        .fill(LinearGradient(colors: [violet, teal], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geometry.size.width * session.progress)
                }
            }
            .frame(height: 12)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Round progress")
            .accessibilityValue("\(session.reviewedCount) of \(session.cards.count) cards reviewed")

            Text(usesDetailedCards ? "Recall first. Then check your reasoning." : "Try answering from memory before you reveal the answer.")
                .font(.system(.subheadline, design: .rounded))
                .foregroundColor(ink.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func practiceCard(_ card: StudyPracticeCard) -> some View {
        Button {
            revealAnswer()
        } label: {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    if usesDetailedCards {
                        Image(systemName: "sparkles").font(.title2).foregroundColor(violet).accessibilityHidden(true)
                    } else if !dynamicTypeSize.isAccessibilitySize {
                        studyBuddy(celebrating: session.isAnswerRevealed)
                    }
                    Spacer(minLength: 0)
                    Text(session.isAnswerRevealed ? "Answer" : "Question")
                        .font(.system(.caption, design: .rounded).weight(.bold))
                        .tracking(0.8)
                        .foregroundColor(session.isAnswerRevealed ? teal : violet)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color.white.opacity(0.85), in: Capsule())
                }

                Text(session.isAnswerRevealed ? card.answer : card.question)
                    .font(.system(usesDetailedCards ? (session.isAnswerRevealed ? .body : .title3) : (session.isAnswerRevealed ? .title2 : .title), design: .rounded).weight(session.isAnswerRevealed ? .semibold : .bold))
                    .lineSpacing(5)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)

                Text(session.isAnswerRevealed ? "How did you do? Choose below." : "Think it through, then tap to reveal.")
                    .font(.system(.footnote, design: .rounded))
                    .foregroundColor(ink.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(24)
            .frame(maxWidth: .infinity, minHeight: 310, alignment: .topLeading)
            .background(session.isAnswerRevealed ? mint : lavender, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(Color.white, lineWidth: 2)
            }
            .shadow(color: violet.opacity(0.08), radius: 18, x: 0, y: 8)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(session.isAnswerRevealed ? "Answer. \(card.answer)" : "Question. \(card.question)")
        .accessibilityHint(session.isAnswerRevealed ? "Choose Review again or Got it below." : "Double tap to reveal the answer.")
        .accessibilityFocused($accessibilityFocus, equals: .card)
        .accessibilityIdentifier("practice.card")
    }

    private func practiceControls(_ card: StudyPracticeCard) -> some View {
        VStack(spacing: 12) {
            if session.isAnswerRevealed {
                Button {
                    updateSession { $0.rate(.gotIt, for: card.id) }
                } label: {
                    actionLabel("Got it", icon: "checkmark", prominent: true)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Mark this card as recalled and move to the next card.")
                .accessibilityIdentifier("practice.gotIt")

                Button {
                    updateSession { $0.rate(.reviewAgain, for: card.id) }
                } label: {
                    actionLabel("Review again", icon: "arrow.counterclockwise", prominent: false)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Save this card for another round and move to the next card.")
                .accessibilityIdentifier("practice.reviewAgain")

                Button {
                    chat = .cards([card], title: title, sourceLabel: "Current practice card · " + subtitle)
                } label: { Label("Ask about this card", systemImage: "bubble.left.and.bubble.right") }
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("practice.chat")
            } else {
                Button { revealAnswer() } label: {
                    actionLabel("Reveal answer", icon: "arrow.turn.down.right", prominent: true)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("practice.reveal")
            }
        }
    }

    private var completionContent: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 14) {
                studyBuddy(celebrating: true)
                Image(systemName: "sparkles")
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .foregroundColor(violet)
                    .accessibilityHidden(true)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("A little more\nconfident.")
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($accessibilityFocus, equals: .summary)
                Text("You finished \(session.roundNumber == 1 ? "this deck" : "this review round"). Taking time to recall is part of learning.")
                    .font(.system(.body, design: .rounded))
                    .foregroundColor(ink.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 18) {
                Text(session.roundNumber == 1 ? "YOUR SESSION" : "THIS ROUND")
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .tracking(0.8)
                    .foregroundColor(violet)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(lavender, in: Capsule())

                Label("\(session.rememberedCount) of \(session.cards.count)", systemImage: "star.fill")
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .foregroundColor(teal)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(mint, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .accessibilityLabel("You marked \(session.rememberedCount) of \(session.cards.count) cards as Got it")

                Text("cards you marked “Got it”")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundColor(ink.opacity(0.75))

                Divider()

                Label(
                    session.missedCards.isEmpty
                        ? "You recalled every card in this round."
                        : "\(session.missedCards.count) \(session.missedCards.count == 1 ? "card is" : "cards are") ready for another look.",
                    systemImage: session.missedCards.isEmpty ? "checkmark.circle" : "arrow.counterclockwise"
                )
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(session.missedCards.isEmpty ? mint : coral, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(lavender, lineWidth: 2)
            }
            .accessibilityIdentifier("practice.summary")

            VStack(spacing: 12) {
                if !session.missedCards.isEmpty {
                    Button {
                        updateSession { $0.retryMissedCards() }
                    } label: {
                        actionLabel("Practice \(session.missedCards.count) again", icon: "arrow.counterclockwise", prominent: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("practice.retryMissed")
                }

                Button {
                    updateSession { $0.restart() }
                } label: {
                    actionLabel("Restart deck", icon: "rectangle.stack", prominent: session.missedCards.isEmpty)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("practice.restart")

                Button("Done") { dismiss() }
                    .font(.system(.body, design: .rounded).weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .accessibilityIdentifier("practice.done")
            }

            Text("Your ratings reflect your own recall in this session, not a predicted exam score.")
                .font(.system(.footnote, design: .rounded))
                .foregroundColor(ink.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 12)
    }

    private func actionLabel(_ title: String, icon: String, prominent: Bool) -> some View {
        Label(title, systemImage: icon)
            .font(.system(.body, design: .rounded).weight(.bold))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 24)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .foregroundColor(prominent ? .white : ink)
            .background(prominent ? teal : coral, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(prominent ? teal : Color.white, lineWidth: 2)
            }
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// A tiny cell companion, drawn natively so it stays crisp at every scale.
    private func studyBuddy(celebrating: Bool) -> some View {
        ZStack {
            Circle()
                .fill(coral)
                .frame(width: 13, height: 13)
                .offset(x: 41, y: -29)
            Circle()
                .fill(violet.opacity(0.30))
                .frame(width: 8, height: 8)
                .offset(x: -43, y: 25)
            Capsule()
                .fill(mint)
                .frame(width: 84, height: 65)
                .overlay {
                    Capsule().stroke(teal.opacity(0.55), lineWidth: 2)
                }
                .rotationEffect(.degrees(-12))
            Circle()
                .fill(lavender)
                .frame(width: 48, height: 48)
                .overlay {
                    Circle().stroke(violet.opacity(0.22), lineWidth: 1.5)
                }
            HStack(spacing: 13) {
                Capsule().fill(ink).frame(width: 4, height: 6)
                Capsule().fill(ink).frame(width: 4, height: 6)
            }
            .offset(y: -4)
            Path { path in
                path.move(to: CGPoint(x: 43, y: 45))
                path.addQuadCurve(to: CGPoint(x: 57, y: 45), control: CGPoint(x: 50, y: 56))
            }
            .stroke(ink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            if celebrating {
                Image(systemName: "sparkle")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(violet)
                    .offset(x: -35, y: -28)
            }
        }
        .frame(width: 100, height: 82)
        .accessibilityHidden(true)
    }

    private func revealAnswer() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
            updateSession { $0.revealAnswer() }
        }
        accessibilityFocus = .card
    }

    private func updateSession(_ change: (inout StudyPracticeSession) -> Void) {
        guard accountRevision == progressStore.accountRevision else { return }
        var updated = session
        change(&updated)
        guard updated != session else { return }
        hasInteracted = true
        session = updated
        saveProgress()
    }

    private func saveProgress() {
        guard accountRevision == progressStore.accountRevision,
              session.isValid(originalCards: originalCards) else { return }
        checkpointSaveFailed = !progressStore.saveCheckpoint(session.checkpoint(title: title), id: checkpointID)
    }

    private func restoreArrivingCheckpoint() {
        guard accountRevision == progressStore.accountRevision else {
            session = StudyPracticeSession(cards: []); chat = nil; dismiss(); return
        }
        // A later cloud fetch can resume an untouched screen, but cannot move
        // the student away from a card they have begun working on locally.
        guard !hasInteracted,
              let checkpoint = progressStore.checkpoint(id: checkpointID, as: StudyPracticeCheckpoint.self),
              let restored = StudyPracticeSession.restore(checkpoint, cards: originalCards, title: title) else { return }
        session = restored
    }
}

struct StudyPracticeSessionView_Previews: PreviewProvider {
    static var previews: some View {
        StudyPracticeSessionView()
    }
}
