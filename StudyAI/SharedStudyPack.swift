import Foundation
import Combine
import FirebaseAuth
import FirebaseFunctions

struct SharedPackCard: Codable, Equatable, Identifiable {
    var id = UUID().uuidString.lowercased()
    var question = ""
    var answer = ""
}

struct SharedPackQuestion: Codable, Equatable, Identifiable {
    var id = UUID().uuidString.lowercased()
    var prompt = ""
    var options = ["", "", "", ""]
    var correctOptionIndex = 0
    var explanation = ""
}

struct SharedPackContent: Codable, Equatable {
    var schemaVersion = 1
    var title = ""
    var notes = ""
    var cards: [SharedPackCard] = []
    var questions: [SharedPackQuestion] = []

    init() {}

    /// An explicit generated-content snapshot. Source drafts, photos, account
    /// metadata, and private chat history are never part of this payload.
    init(studySet: ImportedStudySet) {
        title = studySet.title
        notes = ([studySet.summary] + studySet.keyPoints.map { "• \($0)" } + studySet.sourceWarnings).joined(separator: "\n\n")
        cards = studySet.flashcards.map { SharedPackCard(question: $0.question, answer: $0.answer) }
        questions = studySet.questions.map { SharedPackQuestion(prompt: $0.prompt, options: $0.options, correctOptionIndex: $0.correctOptionIndex, explanation: $0.explanation) }
    }

    func validate() throws {
        guard schemaVersion == 1, cards.count <= 50, questions.count <= 20 else { throw SharedPackError.invalidContent }
        try Self.validateText(title, max: 120)
        try Self.validateText(notes, max: 12_000, optional: true)
        guard !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !cards.isEmpty || !questions.isEmpty else { throw SharedPackError.emptyContent }
        let ids = cards.map(\.id) + questions.map(\.id)
        guard Set(ids.map { $0.lowercased() }).count == ids.count, ids.allSatisfy({ UUID(uuidString: $0) != nil }) else { throw SharedPackError.invalidContent }
        for card in cards {
            try Self.validateText(card.question, max: 700)
            try Self.validateText(card.answer, max: 1_500)
        }
        for question in questions {
            try Self.validateText(question.prompt, max: 700)
            try Self.validateText(question.explanation, max: 1_500)
            guard question.options.count == 4, (0..<4).contains(question.correctOptionIndex), Set(question.options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }).count == 4 else { throw SharedPackError.invalidContent }
            for option in question.options { try Self.validateText(option, max: 350) }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        guard try encoder.encode(self).count <= 80_000 else { throw SharedPackError.invalidContent }
    }

    static func validateText(_ text: String, max: Int, optional: Bool = false) throws {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (optional || !clean.isEmpty), clean.unicodeScalars.count <= max, clean.utf8.count <= max * 4,
              !clean.unicodeScalars.contains(where: { ($0.value < 32 && ![9, 10, 13].contains($0.value)) || $0.value == 127 }),
              clean.range(of: "</?[A-Za-z!][^>]*>", options: .regularExpression) == nil else { throw SharedPackError.invalidContent }
    }

    func payload() throws -> [String: Any] {
        try validate()
        guard let data = try JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String: Any] else { throw SharedPackError.invalidContent }
        return data
    }
}

struct SharedPackSummary: Decodable, Equatable, Identifiable {
    let id: String
    let title: String
    let version: Int
    let cardCount: Int
    let questionCount: Int
    let canEdit: Bool
    let reportCount: Int
    let updatedAt: Double
}

struct SharedPackReport: Decodable, Equatable, Identifiable {
    let id: String
    let targetID: String
    let reason: String
    let detail: String
    let status: String
    let version: Int
    let resolution: String
    let canResolve: Bool
}

struct SharedStudyPack: Decodable, Equatable, Identifiable {
    let id: String
    let version: Int
    let content: SharedPackContent
    let canEdit: Bool
    let reportCount: Int
    let reports: [SharedPackReport]
    let updatedAt: Double

    var practiceCards: [StudyPracticeCard] {
        content.cards.map { StudyPracticeCard(id: "pack-\(id)-\($0.id)", question: $0.question, answer: $0.answer) }
    }

    func reportTargetLabel(_ targetID: String) -> String {
        if targetID == "pack" { return "Pack notes or overall content" }
        if let index = content.cards.firstIndex(where: { $0.id == targetID }) {
            return "Card \(index + 1): \(content.cards[index].question)"
        }
        if let index = content.questions.firstIndex(where: { $0.id == targetID }) {
            return "Question \(index + 1): \(content.questions[index].prompt)"
        }
        return "Item removed since this report"
    }

    func practiceTest(courseID: String) -> APPracticeTest {
        APPracticeTest(id: "shared-pack-\(id)-v\(version)", title: content.title, courseID: courseID,
                       summary: "Classmate practice · Version \(version)", questions: content.questions.map {
            APTestQuestion(id: $0.id, unitNumber: 0, prompt: $0.prompt, options: $0.options,
                           correctOptionIndex: $0.correctOptionIndex, explanation: $0.explanation)
        })
    }
}

struct SharedPackDraft: Identifiable, Equatable {
    var id = UUID().uuidString.lowercased()
    var requestID = UUID().uuidString.lowercased()
    var expectedVersion = 0
    var content = SharedPackContent()

    init(pack: SharedStudyPack? = nil, studySet: ImportedStudySet? = nil) {
        if let pack { id = pack.id; expectedVersion = pack.version; content = pack.content }
        else if let studySet { content = SharedPackContent(studySet: studySet) }
    }
}

enum SharedPackError: LocalizedError {
    case invalidContent, emptyContent, invalidResponse, accountChanged
    var errorDescription: String? {
        switch self {
        case .invalidContent: return "Check the pack title and text. Use plain text, up to 50 cards and 20 quiz questions, with four distinct options and an explanation for each question."
        case .emptyContent: return "Add notes, a flashcard, or a quiz question before sharing this pack."
        case .invalidResponse: return "This study pack couldn't be read. Refresh it or update the app and try again."
        case .accountChanged: return "Your account or library access changed. Reopen the library to continue."
        }
    }
    static func message(_ error: Error) -> String {
        if let local = error as? SharedPackError { return local.localizedDescription }
        if error is SharedLibraryError { return SharedPackError.invalidResponse.localizedDescription }
        let value = error as NSError
        if value.domain == FunctionsErrorDomain, let code = FunctionsErrorCode(rawValue: value.code) {
            switch code {
            case .notFound, .unimplemented: return "Class study packs aren't available, or this pack was removed. Existing shared cards are still available. Refresh or try again later."
            case .aborted: return "A classmate changed this pack. Your edits are still here. Close the editor, refresh the pack, and apply your changes to the latest version."
            case .permissionDenied: return "You no longer have access, or only the pack contributor and library owner can make this change."
            case .failedPrecondition: return "This pack or retry is no longer current. Refresh the pack before trying again."
            case .resourceExhausted: return "This library has reached a pack or feedback limit. Try again later, remove an old pack, or start a new library."
            case .invalidArgument: return SharedPackError.invalidContent.localizedDescription
            case .unauthenticated: return "Please sign in again to open class study packs."
            default: break
            }
        }
        return "The study pack couldn't sync. Check your connection and try again. Your edits are still here."
    }
}

@MainActor final class SharedStudyPackStore: ObservableObject {
    let libraryID: String
    let courseID: String
    @Published private(set) var packs: [SharedPackSummary] = []
    @Published private(set) var pack: SharedStudyPack?
    @Published private(set) var isBusy = false
    @Published private(set) var isSignedIn: Bool
    @Published private(set) var accountRevision = 0
    @Published private(set) var requiresReopen = false
    @Published var errorMessage: String?
    private let client: SharedLibraryCalling
    private let userID: () -> String?
    private var activeUserID: String?
    private var generation = 0
    private var authListener: AuthStateDidChangeListenerHandle?

    init(libraryID: String, courseID: String, client: SharedLibraryCalling = FirebaseSharedLibraryClient(),
         userID: @escaping () -> String? = { Auth.auth().currentUser?.uid }, observeAuth: Bool = true) {
        self.libraryID = libraryID; self.courseID = courseID; self.client = client; self.userID = userID
        activeUserID = userID(); isSignedIn = activeUserID != nil
        if observeAuth {
            authListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
                let uid = user?.uid
                Task { @MainActor [weak self] in self?.receiveAuthState(uid) }
            }
        }
    }
    deinit { if let authListener { Auth.auth().removeStateDidChangeListener(authListener) } }
    func receiveAuthState(_ uid: String?) {
        guard uid != activeUserID else { return }
        activeUserID = uid; isSignedIn = uid != nil; invalidate()
    }
    private func invalidate() {
        generation += 1; accountRevision += 1; pack = nil; packs = []; isBusy = false; requiresReopen = true
        errorMessage = SharedPackError.accountChanged.localizedDescription
    }
    func cancelPending() { generation += 1; isBusy = false }
    private func perform(_ name: String, _ data: [String: Any], apply: (Any) throws -> Void) async -> Bool {
        receiveAuthState(userID())
        guard !isBusy, !requiresReopen, !Task.isCancelled else { return false }
        guard SharedLibraryValidation.hex(libraryID, length: 32), APStudyCatalog.course(id: courseID) != nil else {
            errorMessage = SharedPackError.invalidContent.localizedDescription; return false
        }
        guard let uid = activeUserID else { errorMessage = SharedLibraryError.signInRequired.localizedDescription; return false }
        let token = generation
        var input = data; input["libraryID"] = libraryID; input["expectedUserID"] = uid
        isBusy = true; errorMessage = nil
        defer { if token == generation { isBusy = false } }
        do {
            let response = try await client.call(name, data: input)
            receiveAuthState(userID())
            guard token == generation, activeUserID == uid, !Task.isCancelled else { return false }
            try apply(response)
            return true
        } catch {
            receiveAuthState(userID())
            guard token == generation, activeUserID == uid, !Task.isCancelled else { return false }
            let failure = error as NSError
            if failure.domain == FunctionsErrorDomain && failure.code == FunctionsErrorCode.permissionDenied.rawValue {
                invalidate()
            }
            if name == "sharedPackResolve", failure.domain == FunctionsErrorDomain,
               failure.code == FunctionsErrorCode.notFound.rawValue {
                errorMessage = "This pack or feedback changed. Close this form and refresh the pack before resolving it."
            } else {
                errorMessage = SharedPackError.message(error)
            }
            return false
        }
    }
    func refresh() async {
        _ = await perform("sharedPackList", [:]) { value in
            struct Response: Decodable { let packs: [SharedPackSummary] }
            let result = try SharedLibraryResponse.decode(Response.self, from: value, maximumBytes: 50_000).packs
            guard result.count <= 30, Set(result.map { $0.id.lowercased() }).count == result.count,
                  result.allSatisfy({ UUID(uuidString: $0.id) != nil && (1...1_000_000_000).contains($0.version)
                      && (0...50).contains($0.cardCount) && (0...20).contains($0.questionCount)
                      && (0...60).contains($0.reportCount) && $0.updatedAt.isFinite && $0.updatedAt >= 0 }) else { throw SharedPackError.invalidResponse }
            for summary in result { try SharedPackContent.validateText(summary.title, max: 120) }
            packs = result
        }
    }
    func open(_ id: String) async {
        guard !isBusy else { return }
        guard UUID(uuidString: id) != nil else { errorMessage = SharedPackError.invalidContent.localizedDescription; return }
        pack = nil
        _ = await perform("sharedPackGet", ["packID": id]) { try applyPack($0, expectedID: id) }
    }
    private func applyPack(_ value: Any, expectedID: String) throws {
        struct Response: Decodable { let pack: SharedStudyPack }
        let result = try SharedLibraryResponse.decode(Response.self, from: value, maximumBytes: 450_000).pack
        guard UUID(uuidString: result.id) != nil, result.id == expectedID.lowercased(), (1...1_000_000_000).contains(result.version),
              result.reports.count <= 60, Set(result.reports.map(\.id)).count == result.reports.count,
              (0...60).contains(result.reportCount), result.updatedAt.isFinite, result.updatedAt >= 0 else { throw SharedPackError.invalidResponse }
        guard result.reports.allSatisfy({ ["open", "resolved"].contains($0.status) && ["confusing", "incorrect", "other"].contains($0.reason)
            && (1...result.version).contains($0.version) && SharedLibraryValidation.hex($0.id, length: 64)
            && ($0.targetID == "pack" || UUID(uuidString: $0.targetID) != nil) }) else { throw SharedPackError.invalidResponse }
        for report in result.reports {
            try SharedPackContent.validateText(report.detail, max: 500)
            try SharedPackContent.validateText(report.resolution, max: 500, optional: true)
        }
        try result.content.validate()
        pack = result
    }
    @discardableResult func save(_ draft: SharedPackDraft) async -> Bool {
        do {
            guard UUID(uuidString: draft.id) != nil, UUID(uuidString: draft.requestID) != nil,
                  (0...1_000_000_000).contains(draft.expectedVersion) else { throw SharedPackError.invalidContent }
            let content = try draft.content.payload()
            return await perform("sharedPackSave", ["packID": draft.id.lowercased(), "requestID": draft.requestID.lowercased(), "expectedVersion": draft.expectedVersion, "content": content]) {
                try applyPack($0, expectedID: draft.id)
            }
        } catch { errorMessage = SharedPackError.message(error); return false }
    }
    @discardableResult func remove(_ target: SharedStudyPack) async -> Bool {
        guard UUID(uuidString: target.id) != nil, (1...1_000_000_000).contains(target.version) else { errorMessage = SharedPackError.invalidContent.localizedDescription; return false }
        return await perform("sharedPackDelete", ["packID": target.id, "expectedVersion": target.version]) { value in
            guard (value as? [String: Any])?["deleted"] as? Bool == true else { throw SharedPackError.invalidResponse }
            pack = nil; packs.removeAll { $0.id == target.id }
        }
    }
    @discardableResult func report(pack target: SharedStudyPack, targetID: String, reason: String, detail: String, requestID: String) async -> Bool {
        guard UUID(uuidString: target.id) != nil, UUID(uuidString: requestID) != nil,
              (1...1_000_000_000).contains(target.version), ["confusing", "incorrect", "other"].contains(reason),
              targetID == "pack" || target.content.cards.contains(where: { $0.id == targetID }) || target.content.questions.contains(where: { $0.id == targetID })
        else { errorMessage = SharedPackError.invalidContent.localizedDescription; return false }
        do { try SharedPackContent.validateText(detail, max: 500) }
        catch { errorMessage = "Explain the issue in 1–500 characters."; return false }
        return await perform("sharedPackReport", ["packID": target.id, "expectedVersion": target.version, "targetID": targetID,
                                                   "reason": reason, "detail": detail, "requestID": requestID.lowercased()]) { try applyPack($0, expectedID: target.id) }
    }
    @discardableResult func resolve(pack target: SharedStudyPack, reportID: String, resolution: String) async -> Bool {
        guard UUID(uuidString: target.id) != nil, (1...1_000_000_000).contains(target.version), SharedLibraryValidation.hex(reportID, length: 64)
        else { errorMessage = SharedPackError.invalidContent.localizedDescription; return false }
        do { try SharedPackContent.validateText(resolution, max: 500) }
        catch { errorMessage = "Explain what was corrected or clarified in 1–500 characters."; return false }
        return await perform("sharedPackResolve", ["packID": target.id, "expectedVersion": target.version, "reportID": reportID, "resolution": resolution]) { try applyPack($0, expectedID: target.id) }
    }
}
