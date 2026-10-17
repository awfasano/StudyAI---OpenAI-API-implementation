import Foundation
import Observation
import StudySpatialCore

@MainActor @Observable
final class AnatomyState {
    var selectedPart: AnatomyPart = .heart
    var system: AnatomySystem = .all {
        didSet {
            if system != .all, selectedPart.system != system,
               let first = AnatomyPart.allCases.first(where: { $0.system == system }) {
                selectedPart = first
            }
        }
    }
    var rotation = 0.0
    var isolateSelection = false
    var showLabels = true
    var volumeIsOpen = false

    var visibleParts: [AnatomyPart] {
        if isolateSelection { return [selectedPart] }
        return AnatomyPart.allCases.filter { system == .all || $0.system == system }
    }
    var sceneSignature: String {
        "\(system.rawValue):\(selectedPart.rawValue):\(isolateSelection):\(showLabels)"
    }
    func select(_ part: AnatomyPart) {
        if system != .all, part.system != system { system = .all }
        selectedPart = part
    }
    func rotate(by degrees: Double) {
        guard degrees.isFinite else { return }
        rotation = (rotation + degrees).truncatingRemainder(dividingBy: 360)
    }
    func resetView() { rotation = 0; isolateSelection = false; showLabels = true }
}

/// Device-local practice. No account, network, or health data is involved.
@MainActor @Observable
final class AnatomyPractice {
    private(set) var history: [String: Int] = [:]
    private(set) var answers: [String: Int] = [:]
    private(set) var questionIDs = AnatomyCatalog.questions.map(\.id)
    private(set) var index = 0
    private(set) var isReview = false
    private(set) var restorationNotice: String?
    private let defaults: UserDefaults
    private let key = "anatomy.practice.v1"

    private struct Snapshot: Codable {
        let version: Int
        let signatures: [String: String]
        let history: [String: Int]
        let answers: [String: Int]
        let questionIDs: [String]
        let index: Int
        let isReview: Bool
    }
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        guard let data = defaults.data(forKey: key) else { return }
        guard let saved = try? JSONDecoder().decode(Snapshot.self, from: data), saved.version == 1 else {
            restorationNotice = "Your saved practice could not be read. A fresh round is ready."
            return
        }
        let questions = Dictionary(uniqueKeysWithValues: AnatomyCatalog.questions.map { ($0.id, $0) })
        func valid(_ id: String, _ answer: Int) -> Bool {
            guard let question = questions[id], saved.signatures[id] == Self.signature(question) else { return false }
            return question.options.indices.contains(answer)
        }
        history = saved.history.filter { valid($0.key, $0.value) }
        let ids = saved.questionIDs.filter { questions[$0] != nil }
        if !ids.isEmpty, Set(ids).count == ids.count {
            questionIDs = ids
            answers = saved.answers.filter { ids.contains($0.key) && valid($0.key, $0.value) }
            index = min(max(saved.index, 0), ids.count - 1)
            isReview = saved.isReview
        }
    }
    var questions: [AnatomyQuestion] {
        questionIDs.compactMap { id in AnatomyCatalog.questions.first { $0.id == id } }
    }
    var current: AnatomyQuestion { questions[index] }
    var completedCount: Int { answers.count }
    var correctCount: Int { questions.filter { answers[$0.id] == $0.correctIndex }.count }
    var isComplete: Bool { answers.count == questions.count }
    var missedIDs: [String] {
        AnatomyCatalog.questions.filter { question in
            guard let answer = history[question.id] else { return false }
            return answer != question.correctIndex
        }.map(\.id)
    }
    var learnedCount: Int { AnatomyCatalog.questions.filter { history[$0.id] == $0.correctIndex }.count }
    func answer(_ choice: Int) {
        let question = current
        guard question.options.indices.contains(choice), answers[question.id] == nil else { return }
        answers[question.id] = choice
        history[question.id] = choice
        save()
    }
    func move(_ offset: Int) {
        let (candidate, overflow) = index.addingReportingOverflow(offset)
        index = overflow ? (offset > 0 ? questions.count - 1 : 0) : min(max(candidate, 0), questions.count - 1)
        save()
    }
    func startAll() { start(ids: AnatomyCatalog.questions.map(\.id), review: false) }
    func startReview() {
        let ids = missedIDs
        guard !ids.isEmpty else { return }
        start(ids: ids, review: true)
    }
    func findUnanswered() {
        if let next = questionIDs.firstIndex(where: { answers[$0] == nil }) { index = next; save() }
    }
    private func start(ids: [String], review: Bool) {
        questionIDs = ids; answers = [:]; index = 0; isReview = review; save()
    }
    private static func signature(_ question: AnatomyQuestion) -> String {
        // Encode the exact question, option order, and key so edits invalidate old answers.
        let fields = [question.prompt] + question.options + [String(question.correctIndex)]
        return fields.map { "\($0.utf8.count):\($0)" }.joined()
    }
    private func save() {
        let saved = Snapshot(version: 1,
                             signatures: Dictionary(uniqueKeysWithValues: AnatomyCatalog.questions.map { ($0.id, Self.signature($0)) }),
                             history: history, answers: answers, questionIDs: questionIDs, index: index, isReview: isReview)
        guard let data = try? JSONEncoder().encode(saved) else { return }
        defaults.set(data, forKey: key)
        restorationNotice = nil
    }
}
