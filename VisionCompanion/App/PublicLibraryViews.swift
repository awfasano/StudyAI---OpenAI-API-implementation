import SwiftUI
import StudySpatialCore

struct PublicLibraryBrowser: View {
    @Environment(SpatialLibraryStore.self) private var library
    @State private var search = ""
    @State private var selectedPack: StudyPack?
    @State private var openError: String?
    @State private var openTask: Task<Void, Never>?
    @State private var refreshTask: Task<Void, Never>?
    @State private var requestID: UUID?

    private var filteredPacks: [StudyPackSummary] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let packs = library.manifest?.packs ?? []
        guard !query.isEmpty else { return packs }
        return packs.filter {
            "\($0.title) \($0.courseTitle) \($0.summary)".localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your next lightbulb moment").font(.largeTitle.bold())
                    Text("Explore the shared AIcademy collection: guides, flashcards, and practice questions.")
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button {
                    openError = nil
                    refreshTask?.cancel()
                    refreshTask = Task { await library.refresh() }
                } label: {
                    Label("Refresh collection", systemImage: "arrow.clockwise")
                }
                .disabled(library.isRefreshing || library.openingID != nil)
            }
            TextField("Search topics or AP courses", text: $search)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Search study packs")
            if library.isRefreshing {
                ProgressView("Checking the collection…").controlSize(.small)
            }
            if let status = library.status {
                Label(status, systemImage: library.isOffline ? "wifi.slash" : "info.circle")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let openError {
                Label(openError, systemImage: "exclamationmark.circle")
                    .font(.subheadline).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("public-library-error")
            }
            if filteredPacks.isEmpty {
                ContentUnavailableView {
                    Label(search.isEmpty ? "Ready when you are" : "No matching packs", systemImage: "rectangle.stack")
                } description: {
                    Text(search.isEmpty
                         ? "Refresh the collection to find public study packs. The three spatial lessons are always available offline."
                         : "Try a different topic or search for Biology, Calculus, or History.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Text("\(filteredPacks.count) pack\(filteredPacks.count == 1 ? "" : "s")\(library.isOffline ? " · saved collection" : "")")
                    .font(.caption).foregroundStyle(.secondary)
                List(filteredPacks) { summary in
                    Button { open(summary) } label: {
                        HStack(alignment: .center, spacing: 18) {
                            Image(systemName: symbol(for: summary.courseID))
                                .font(.title2).foregroundStyle(accent(for: summary.courseID))
                                .frame(width: 40)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(summary.courseTitle.uppercased())
                                    .font(.caption2.bold()).tracking(1)
                                    .foregroundStyle(accent(for: summary.courseID))
                                Text(summary.title).font(.headline)
                                Text(summary.summary).font(.subheadline).foregroundStyle(.secondary)
                                    .lineLimit(3)
                                Text("\(summary.cardCount) cards · \(summary.questionCount) questions")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            if library.openingID == summary.id {
                                ProgressView().accessibilityLabel("Opening \(summary.title)")
                            } else {
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }
                        }.padding(.vertical, 10).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(library.openingID != nil || library.isRefreshing)
                    .accessibilityHint("Open guide, flashcards, and quiz")
                }
                .listStyle(.plain)
            }
            Text("Up to 20 recently opened packs can be saved on this Vision Pro for offline study. Practice answers stay in the open session and are not synced to your phone.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(28)
        .sheet(item: $selectedPack, onDismiss: cancelOpen) { pack in
            StudyPackReader(pack: pack).id(pack.catalogSummary.cacheKey)
        }
        .task {
            if library.manifest == nil { await library.refresh() }
        }
        .onDisappear {
            cancelOpen()
            refreshTask?.cancel()
            refreshTask = nil
        }
    }

    private func open(_ summary: StudyPackSummary) {
        cancelOpen()
        openError = nil
        let currentRequest = UUID()
        requestID = currentRequest
        openTask = Task { @MainActor in
            do {
                let pack = try await library.open(summary)
                try Task.checkCancellation()
                guard requestID == currentRequest else { return }
                selectedPack = pack
                openTask = nil
            } catch is CancellationError {
                // Leaving this view or starting another request cancels presentation.
            } catch {
                guard !Task.isCancelled, requestID == currentRequest else { return }
                openError = error.localizedDescription
                openTask = nil
            }
        }
    }

    private func cancelOpen() {
        requestID = nil
        openTask?.cancel()
        openTask = nil
    }

    private func symbol(for courseID: String) -> String {
        switch courseID {
        case "ap-biology": return "leaf.fill"
        case "ap-calculus-ab": return "function"
        default: return "clock.arrow.circlepath"
        }
    }

    private func accent(for courseID: String) -> Color {
        switch courseID {
        case "ap-biology": return .mint
        case "ap-calculus-ab": return .cyan
        default: return .orange
        }
    }
}

struct StudyPackReader: View {
    let pack: StudyPack
    @Environment(\.dismiss) private var dismiss
    @Environment(SpatialLibraryStore.self) private var library
    @State private var section = ReaderSection.guide
    @State private var cardIndex = 0
    @State private var cardRevealed = false
    @State private var questionIndex = 0
    @State private var answers: [String: Int] = [:]

    private enum ReaderSection: String, CaseIterable, Identifiable {
        case guide = "Guide", cards = "Cards", quiz = "Quiz"
        var id: String { rawValue }
    }
    private var correctCount: Int {
        pack.content.questions.filter { answers[$0.id] == $0.correctOptionIndex }.count
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(pack.catalogSummary.courseTitle).font(.caption.bold()).foregroundStyle(.mint)
                    Text(pack.content.title).font(.title.bold()).fixedSize(horizontal: false, vertical: true)
                    if library.lastOpenWasOffline {
                        Label("Saved offline copy", systemImage: "wifi.slash")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Practice progress stays in this session. Closing the pack resets your answers; progress is not synced to your phone.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Picker("Study mode", selection: $section) {
                    ForEach(ReaderSection.allCases) { value in Text(value.rawValue).tag(value) }
                }.pickerStyle(.segmented)
                switch section {
                case .guide: guide
                case .cards: cards
                case .quiz: quiz
                }
            }
            .padding(28)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .navigationTitle("Study pack")
            .navigationBarTitleDisplayMode(.inline)
        }
        .frame(minWidth: 650, idealWidth: 780, minHeight: 650, idealHeight: 780)
        .onChange(of: pack.catalogSummary.cacheKey) { _, _ in
            section = .guide
            cardIndex = 0
            cardRevealed = false
            resetQuiz()
        }
    }

    private var guide: some View {
        ScrollView {
            if pack.content.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ContentUnavailableView("Try the cards or quiz", systemImage: "rectangle.stack",
                                       description: Text("This pack does not include a written guide."))
            } else {
                Text(pack.content.notes)
                    .font(.body).lineSpacing(5)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var cards: some View {
        if pack.content.cards.isEmpty {
            ContentUnavailableView("No cards in this pack", systemImage: "rectangle.on.rectangle",
                                   description: Text("Try the guide or quiz instead."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let card = pack.content.cards[cardIndex]
            VStack(alignment: .leading, spacing: 18) {
                Text("Card \(cardIndex + 1) of \(pack.content.cards.count)")
                    .font(.subheadline.bold()).foregroundStyle(.secondary)
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        Text("TRY TO RECALL").font(.caption.bold()).tracking(1).foregroundStyle(.mint)
                        Text(card.question).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
                        if cardRevealed {
                            Divider()
                            Text("THE CONNECTION").font(.caption.bold()).tracking(1).foregroundStyle(.mint)
                            Text(card.answer).font(.title3).fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(24)
                    .background(.mint.opacity(0.07), in: RoundedRectangle(cornerRadius: 24))
                }
                .id(card.id)
                Button(cardRevealed ? "Hide answer" : "Reveal answer") { cardRevealed.toggle() }
                    .buttonStyle(.borderedProminent).tint(.mint)
                    .accessibilityHint(cardRevealed ? "Return to the prompt" : "Show the explanation for this card")
                HStack {
                    Button { moveCard(-1) } label: { Label("Previous card", systemImage: "chevron.left") }
                        .disabled(cardIndex == 0)
                    Spacer()
                    if cardIndex == pack.content.cards.count - 1 {
                        Button("Start cards again") { cardIndex = 0; cardRevealed = false }
                    } else {
                        Button { moveCard(1) } label: { Label("Next card", systemImage: "chevron.right") }
                    }
                }.buttonStyle(.bordered)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    @ViewBuilder private var quiz: some View {
        if pack.content.questions.isEmpty {
            ContentUnavailableView("No quiz in this pack", systemImage: "checklist",
                                   description: Text("Try the guide or cards instead."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let question = pack.content.questions[questionIndex]
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Question \(questionIndex + 1) of \(pack.content.questions.count)").font(.subheadline.bold())
                    Spacer()
                    Text("\(answers.count) answered · \(correctCount) correct")
                        .font(.caption).foregroundStyle(.secondary)
                }
                ProgressView(value: Double(answers.count), total: Double(pack.content.questions.count))
                    .tint(.mint)
                    .accessibilityLabel("Quiz progress")
                    .accessibilityValue("\(answers.count) of \(pack.content.questions.count) answered")
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if answers.count == pack.content.questions.count {
                            Label("Practice complete: \(correctCount) of \(pack.content.questions.count) correct", systemImage: "checkmark.seal")
                                .font(.headline).foregroundStyle(.mint)
                            Text("Revisit any question below, or start a fresh attempt.")
                                .font(.subheadline).foregroundStyle(.secondary)
                            Button("Start a fresh attempt", action: resetQuiz).buttonStyle(.bordered)
                            Divider()
                        }
                        Text(question.prompt).font(.title3.bold()).fixedSize(horizontal: false, vertical: true)
                        ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                            answerButton(question: question, index: index, option: option)
                        }
                        if let selection = answers[question.id] {
                            feedback(question: question, selection: selection)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
                }.id(question.id)
                HStack {
                    Button { questionIndex -= 1 } label: { Label("Previous question", systemImage: "chevron.left") }
                        .disabled(questionIndex == 0)
                    Spacer()
                    if questionIndex == pack.content.questions.count - 1 && answers.count < pack.content.questions.count {
                        Button("Find unanswered") {
                            if let index = pack.content.questions.firstIndex(where: { answers[$0.id] == nil }) {
                                questionIndex = index
                            }
                        }
                    } else {
                        Button { questionIndex += 1 } label: { Label("Next question", systemImage: "chevron.right") }
                            .disabled(questionIndex == pack.content.questions.count - 1)
                    }
                }.buttonStyle(.bordered)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func answerButton(question: StudyQuestion, index: Int, option: String) -> some View {
        let selection = answers[question.id]
        let isSelected = selection == index
        let isRevealedCorrect = selection != nil && index == question.correctOptionIndex
        let letter = ["A", "B", "C", "D"][index]
        return Button {
            guard answers[question.id] == nil else { return }
            answers[question.id] = index
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Text(letter).font(.headline).frame(width: 26)
                Text(option).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if isRevealedCorrect {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.mint)
                } else if isSelected {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.orange)
                }
            }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.bordered)
        .disabled(selection != nil)
        .accessibilityLabel("\(letter). \(option)")
        .accessibilityValue(selection == nil ? "" : (isRevealedCorrect ? "Correct answer" : (isSelected ? "Your answer, incorrect" : "Not selected")))
        .accessibilityHint(selection == nil ? "Choose this answer" : "Answer recorded for this attempt")
    }

    private func feedback(question: StudyQuestion, selection: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(selection == question.correctOptionIndex ? "You’ve got it" : "One to practice again",
                  systemImage: selection == question.correctOptionIndex ? "checkmark.seal.fill" : "lightbulb.fill")
                .font(.headline).foregroundStyle(selection == question.correctOptionIndex ? .mint : .orange)
            Text("Correct answer: \(["A", "B", "C", "D"][question.correctOptionIndex]). \(question.options[question.correctOptionIndex])")
                .font(.subheadline.bold()).fixedSize(horizontal: false, vertical: true)
            Text(question.explanation).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 18))
    }

    private func moveCard(_ offset: Int) {
        cardIndex = min(max(cardIndex + offset, 0), pack.content.cards.count - 1)
        cardRevealed = false
    }

    private func resetQuiz() {
        answers = [:]
        questionIndex = 0
    }
}
