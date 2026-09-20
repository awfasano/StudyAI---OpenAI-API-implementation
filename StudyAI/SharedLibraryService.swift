import Foundation
import Combine
import FirebaseAuth
import FirebaseFunctions

struct SharedStudyLibrary: Identifiable, Decodable, Equatable {
    let id: String
    let title: String
    let courseID: String
    let cardCount: Int
    let memberCount: Int
    let isOwner: Bool
    let inviteCode: String?
    let updatedAt: Double

    var courseTitle: String { APStudyCatalog.course(id: courseID)?.title ?? "Study library" }
}

struct SharedStudyCard: Identifiable, Decodable, Equatable {
    let id: String
    let question: String
    let answer: String
    let unit: String
    let canEdit: Bool
    var version: Int? = nil
    var currentVersion: Int { version ?? 1 }

    var practiceCard: StudyPracticeCard { StudyPracticeCard(id: id, question: question, answer: answer) }
}

enum SharedLibraryError: LocalizedError {
    case signInRequired, accountChanged, invalidResponse, invalidInput
    var errorDescription: String? {
        switch self {
        case .signInRequired: return "Sign in to create or join a classmate library. AP starter decks are available without an account."
        case .accountChanged: return "Your account changed. Open the library again to continue."
        case .invalidResponse: return "The library response couldn't be read. Please refresh and try again."
        case .invalidInput: return "Check the library details and card text, then try again."
        }
    }
}

enum SharedLibraryResponse {
    static func decode<T: Decodable>(_ type: T.Type, from value: Any?, maximumBytes: Int = 3_000_000) throws -> T {
        guard let value, JSONSerialization.isValidJSONObject(value) else { throw SharedLibraryError.invalidResponse }
        do {
            let data = try JSONSerialization.data(withJSONObject: value)
            guard data.count <= maximumBytes else { throw SharedLibraryError.invalidResponse }
            return try JSONDecoder().decode(type, from: data)
        } catch { throw SharedLibraryError.invalidResponse }
    }

    static func message(for error: Error, operation: String? = nil) -> String {
        if let error = error as? SharedLibraryError { return error.localizedDescription }
        let nsError = error as NSError
        guard nsError.domain == FunctionsErrorDomain,
              let code = FunctionsErrorCode(rawValue: nsError.code) else {
            return "We couldn't reach your library. Check your connection and try again. Your edits are still here."
        }
        switch code {
        case .notFound:
            if operation == "sharedLibraryList" || operation == "sharedLibraryCreate" {
                return "Shared libraries are temporarily unavailable. Please try again later. AP starter decks are still ready to use."
            }
            return "That library or invite wasn't found. Check the code with its owner."
        case .unauthenticated: return "Please sign in again to open your shared libraries."
        case .permissionDenied: return "You no longer have access to this library or permission to change this card."
        case .unimplemented: return "Shared libraries are temporarily unavailable. You can keep practicing with the AP starter decks."
        case .resourceExhausted: return "This library or your account has reached a limit. Try again later or remove an unused library."
        case .invalidArgument: return "Check your title, invite code, and card text, then try again."
        case .failedPrecondition: return "This action isn't available right now. Refresh the library and try again."
        case .aborted: return "A classmate changed this card. Your edits are still here. Close the editor, refresh the library, and apply your changes to the latest card."
        default: return "The library couldn't sync. Check your connection and try again. Your edits are still here."
        }
    }
}

enum SharedLibraryValidation {
    static func hex(_ value: String, length: Int) -> Bool {
        value.utf8.count == length && value.utf8.allSatisfy { (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }
    }
    static func text(_ value: String, maximum: Int, optional: Bool = false) -> Bool {
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return (optional || !clean.isEmpty) && value.utf8.count <= maximum * 4
            && clean.unicodeScalars.count <= maximum
            && !clean.unicodeScalars.contains { ($0.value < 32 && ![9, 10, 13].contains($0.value)) || $0.value == 127 }
            && clean.range(of: "</?[A-Za-z!][^>]*>", options: .regularExpression) == nil
    }
    static func library(_ value: SharedStudyLibrary) -> Bool {
        hex(value.id, length: 32) && text(value.title, maximum: 80)
            && APStudyCatalog.course(id: value.courseID) != nil
            && (0...200).contains(value.cardCount) && (1...30).contains(value.memberCount)
            && value.updatedAt.isFinite && value.updatedAt >= 0
            && (value.inviteCode == nil || hex(value.inviteCode!, length: 20))
    }
    static func card(_ value: SharedStudyCard) -> Bool {
        UUID(uuidString: value.id) != nil && text(value.question, maximum: 500)
            && text(value.answer, maximum: 2_000) && text(value.unit, maximum: 80, optional: true)
            && (1...1_000_000_000).contains(value.currentVersion)
    }
}

protocol SharedLibraryCalling {
    func call(_ name: String, data: [String: Any]) async throws -> Any
}

struct FirebaseSharedLibraryClient: SharedLibraryCalling {
    func call(_ name: String, data: [String: Any]) async throws -> Any {
        try await withCheckedThrowingContinuation { continuation in
            let callable = Functions.functions().httpsCallable(name)
            callable.timeoutInterval = 20
            callable.call(data) { result, error in
                if let error { continuation.resume(throwing: error) }
                else if let data = result?.data { continuation.resume(returning: data) }
                else { continuation.resume(throwing: SharedLibraryError.invalidResponse) }
            }
        }
    }
}

/// No shared content is persisted across accounts. Every async response is scoped
/// to the identity and session generation that requested it.
@MainActor final class SharedLibraryStore: ObservableObject {
    @Published private(set) var libraries: [SharedStudyLibrary] = []
    @Published private(set) var library: SharedStudyLibrary?
    @Published private(set) var cards: [SharedStudyCard] = []
    @Published private(set) var isBusy = false
    @Published private(set) var isSignedIn = false
    /// Changes even for a direct signed-in account switch, so views can discard
    /// copied private cards, editor drafts, and invitation sheets.
    @Published private(set) var accountRevision = 0
    @Published var errorMessage: String?
    private let client: SharedLibraryCalling
    private let userID: () -> String?
    private var generation = 0
    private var activeUserID: String?
    private var authListener: AuthStateDidChangeListenerHandle?

    init(client: SharedLibraryCalling = FirebaseSharedLibraryClient(), userID: @escaping () -> String? = { Auth.auth().currentUser?.uid }, observeAuth: Bool = true) {
        self.client = client
        self.userID = userID
        activeUserID = userID()
        isSignedIn = userID() != nil
        if observeAuth {
            authListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
                let callbackUserID = user?.uid
                Task { @MainActor [weak self] in
                    self?.receiveAuthState(callbackUserID)
                }
            }
        }
    }

    deinit {
        if let authListener { Auth.auth().removeStateDidChangeListener(authListener) }
    }

    func resetForAccountChange() {
        receiveAuthState(userID())
    }

    func receiveAuthState(_ callbackUserID: String?) {
        guard activeUserID != callbackUserID else { return }
        resetState(to: callbackUserID)
    }

    private func resetState(to uid: String?) {
        generation += 1
        activeUserID = uid
        libraries = []
        library = nil
        cards = []
        errorMessage = nil
        isBusy = false
        isSignedIn = uid != nil
        accountRevision += 1
    }

    private func perform(_ name: String, data: [String: Any], apply: (Any) throws -> Void) async -> Bool {
        if userID() != activeUserID {
            receiveAuthState(userID())
            errorMessage = SharedLibraryError.accountChanged.localizedDescription
            return false
        }
        guard !isBusy else { return false }
        guard !Task.isCancelled else { return false }
        guard let uid = userID() else { errorMessage = SharedLibraryError.signInRequired.localizedDescription; return false }
        let requestGeneration = generation
        isBusy = true
        errorMessage = nil
        defer { if generation == requestGeneration { isBusy = false } }
        do {
            var payload = data
            payload["expectedUserID"] = uid
            let result = try await client.call(name, data: payload)
            if userID() != activeUserID { receiveAuthState(userID()) }
            guard generation == requestGeneration, userID() == uid, !Task.isCancelled else { return false }
            try apply(result)
            return true
        } catch {
            if userID() != activeUserID { receiveAuthState(userID()) }
            guard generation == requestGeneration, userID() == uid, !Task.isCancelled else { return false }
            errorMessage = SharedLibraryResponse.message(for: error, operation: name)
            return false
        }
    }

    func refresh() async {
        _ = await perform("sharedLibraryList", data: [:]) { data in
            struct Response: Decodable { let libraries: [SharedStudyLibrary] }
            let result = try SharedLibraryResponse.decode(Response.self, from: data, maximumBytes: 50_000).libraries
            guard result.count <= 20, Set(result.map(\.id)).count == result.count,
                  result.allSatisfy(SharedLibraryValidation.library) else { throw SharedLibraryError.invalidResponse }
            libraries = result
        }
    }

    func open(_ id: String) async {
        guard !isBusy else { return }
        guard SharedLibraryValidation.hex(id, length: 32) else { errorMessage = SharedLibraryError.invalidInput.localizedDescription; return }
        library = nil
        cards = []
        _ = await perform("sharedLibraryGet", data: ["libraryID": id]) { data in
            struct Response: Decodable { let library: SharedStudyLibrary; let cards: [SharedStudyCard] }
            let result = try SharedLibraryResponse.decode(Response.self, from: data)
            guard result.library.id == id, SharedLibraryValidation.library(result.library),
                  result.cards.count <= 200, Set(result.cards.map(\.id)).count == result.cards.count,
                  result.cards.allSatisfy(SharedLibraryValidation.card) else { throw SharedLibraryError.invalidResponse }
            library = result.library
            cards = result.cards
            replaceLibrary(result.library)
        }
    }

    func create(title: String, courseID: String, requestID: String) async -> Bool {
        guard SharedLibraryValidation.text(title, maximum: 80), APStudyCatalog.course(id: courseID) != nil,
              UUID(uuidString: requestID) != nil else { errorMessage = SharedLibraryError.invalidInput.localizedDescription; return false }
        return await changeMembership("sharedLibraryCreate", data: ["title": title, "courseID": courseID, "requestID": requestID.lowercased()])
    }

    func join(code: String) async -> Bool {
        let normalized = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let compact = normalized.filter { !$0.isWhitespace && $0 != "-" }
        guard normalized.count <= 60, SharedLibraryValidation.hex(compact, length: 20) else { errorMessage = SharedLibraryError.invalidInput.localizedDescription; return false }
        return await changeMembership("sharedLibraryJoin", data: ["inviteCode": normalized])
    }

    private func changeMembership(_ name: String, data: [String: Any]) async -> Bool {
        await perform(name, data: data) { value in
            struct Response: Decodable { let library: SharedStudyLibrary }
            let result = try SharedLibraryResponse.decode(Response.self, from: value)
            guard SharedLibraryValidation.library(result.library) else { throw SharedLibraryError.invalidResponse }
            replaceLibrary(result.library)
        }
    }

    private func replaceLibrary(_ updated: SharedStudyLibrary) {
        libraries.removeAll { $0.id == updated.id }
        libraries.insert(updated, at: 0)
    }

    func saveCard(libraryID: String, cardID: String, question: String, answer: String, unit: String, expectedVersion: Int? = nil, requestID: String? = nil) async -> Bool {
        let normalizedID = cardID.lowercased()
        guard SharedLibraryValidation.hex(libraryID, length: 32), UUID(uuidString: normalizedID) != nil,
              SharedLibraryValidation.text(question, maximum: 500), SharedLibraryValidation.text(answer, maximum: 2_000),
              SharedLibraryValidation.text(unit, maximum: 80, optional: true),
              (expectedVersion == nil && requestID == nil) || (expectedVersion.map { (0...1_000_000_000).contains($0) } == true && requestID.flatMap(UUID.init(uuidString:)) != nil)
        else { errorMessage = SharedLibraryError.invalidInput.localizedDescription; return false }
        var input: [String: Any] = ["libraryID": libraryID, "cardID": normalizedID, "question": question, "answer": answer, "unit": unit]
        if let expectedVersion, let requestID { input["expectedVersion"] = expectedVersion; input["requestID"] = requestID.lowercased() }
        let saved = await perform("sharedLibrarySaveCard", data: input) { data in
            struct Response: Decodable { let card: SharedStudyCard }
            let result = try SharedLibraryResponse.decode(Response.self, from: data)
            guard result.card.id == normalizedID, SharedLibraryValidation.card(result.card) else { throw SharedLibraryError.invalidResponse }
            cards.removeAll { $0.id == normalizedID }
            cards.append(result.card)
        }
        if saved { await open(libraryID) }
        return saved
    }

    func deleteCard(libraryID: String, cardID: String, expectedVersion: Int? = nil) async -> Bool {
        guard SharedLibraryValidation.hex(libraryID, length: 32), UUID(uuidString: cardID) != nil,
              expectedVersion == nil || (1...1_000_000_000).contains(expectedVersion!) else { errorMessage = SharedLibraryError.invalidInput.localizedDescription; return false }
        var input: [String: Any] = ["libraryID": libraryID, "cardID": cardID.lowercased()]
        if let expectedVersion { input["expectedVersion"] = expectedVersion }
        let deleted = await perform("sharedLibraryDeleteCard", data: input) { data in
            struct Response: Decodable { let deleted: Bool }
            guard try SharedLibraryResponse.decode(Response.self, from: data).deleted else { throw SharedLibraryError.invalidResponse }
            cards.removeAll { $0.id.lowercased() == cardID.lowercased() }
        }
        if deleted { await open(libraryID) }
        return deleted
    }

    func removeMembership(_ target: SharedStudyLibrary) async -> Bool {
        guard SharedLibraryValidation.library(target) else { errorMessage = SharedLibraryError.invalidInput.localizedDescription; return false }
        return await perform(target.isOwner ? "sharedLibraryDelete" : "sharedLibraryLeave", data: ["libraryID": target.id]) { data in
            guard let response = data as? [String: Any], response[target.isOwner ? "deleted" : "left"] as? Bool == true else { throw SharedLibraryError.invalidResponse }
            libraries.removeAll { $0.id == target.id }
            library = nil
            cards = []
        }
    }
}
