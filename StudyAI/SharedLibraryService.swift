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

    var practiceCard: StudyPracticeCard { StudyPracticeCard(id: id, question: question, answer: answer) }
}

enum SharedLibraryError: LocalizedError {
    case signInRequired, accountChanged, invalidResponse
    var errorDescription: String? {
        switch self {
        case .signInRequired: return "Sign in to create or join a classmate library. AP starter decks are available without an account."
        case .accountChanged: return "Your account changed. Open the library again to continue."
        case .invalidResponse: return "The library response couldn't be read. Please refresh and try again."
        }
    }
}

enum SharedLibraryResponse {
    static func decode<T: Decodable>(_ type: T.Type, from value: Any?) throws -> T {
        guard let value, JSONSerialization.isValidJSONObject(value) else { throw SharedLibraryError.invalidResponse }
        do {
            return try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: value))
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
        default: return "The library couldn't sync. Check your connection and try again. Your edits are still here."
        }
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
        guard !isBusy else { return false }
        guard let uid = userID() else { errorMessage = SharedLibraryError.signInRequired.localizedDescription; return false }
        let requestGeneration = generation
        isBusy = true
        errorMessage = nil
        defer { if generation == requestGeneration { isBusy = false } }
        do {
            let result = try await client.call(name, data: data)
            guard generation == requestGeneration, userID() == uid else { return false }
            try apply(result)
            return true
        } catch {
            guard generation == requestGeneration, userID() == uid else { return false }
            errorMessage = SharedLibraryResponse.message(for: error, operation: name)
            return false
        }
    }

    func refresh() async {
        _ = await perform("sharedLibraryList", data: [:]) { data in
            struct Response: Decodable { let libraries: [SharedStudyLibrary] }
            libraries = try SharedLibraryResponse.decode(Response.self, from: data).libraries
        }
    }

    func open(_ id: String) async {
        guard !isBusy else { return }
        library = nil
        cards = []
        _ = await perform("sharedLibraryGet", data: ["libraryID": id]) { data in
            struct Response: Decodable { let library: SharedStudyLibrary; let cards: [SharedStudyCard] }
            let result = try SharedLibraryResponse.decode(Response.self, from: data)
            guard result.library.id == id else { throw SharedLibraryError.invalidResponse }
            library = result.library
            cards = result.cards
            replaceLibrary(result.library)
        }
    }

    func create(title: String, courseID: String, requestID: String) async -> Bool {
        await changeMembership("sharedLibraryCreate", data: ["title": title, "courseID": courseID, "requestID": requestID.lowercased()])
    }

    func join(code: String) async -> Bool {
        await changeMembership("sharedLibraryJoin", data: ["inviteCode": code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()])
    }

    private func changeMembership(_ name: String, data: [String: Any]) async -> Bool {
        await perform(name, data: data) { value in
            struct Response: Decodable { let library: SharedStudyLibrary }
            let result = try SharedLibraryResponse.decode(Response.self, from: value)
            replaceLibrary(result.library)
        }
    }

    private func replaceLibrary(_ updated: SharedStudyLibrary) {
        libraries.removeAll { $0.id == updated.id }
        libraries.insert(updated, at: 0)
    }

    func saveCard(libraryID: String, cardID: String, question: String, answer: String, unit: String) async -> Bool {
        let normalizedID = cardID.lowercased()
        let saved = await perform("sharedLibrarySaveCard", data: ["libraryID": libraryID, "cardID": normalizedID, "question": question, "answer": answer, "unit": unit]) { data in
            struct Response: Decodable { let card: SharedStudyCard }
            let result = try SharedLibraryResponse.decode(Response.self, from: data)
            guard result.card.id == normalizedID else { throw SharedLibraryError.invalidResponse }
            cards.removeAll { $0.id == normalizedID }
            cards.append(result.card)
        }
        if saved { await open(libraryID) }
        return saved
    }

    func deleteCard(libraryID: String, cardID: String) async -> Bool {
        let deleted = await perform("sharedLibraryDeleteCard", data: ["libraryID": libraryID, "cardID": cardID]) { data in
            struct Response: Decodable { let deleted: Bool }
            guard try SharedLibraryResponse.decode(Response.self, from: data).deleted else { throw SharedLibraryError.invalidResponse }
            cards.removeAll { $0.id == cardID }
        }
        if deleted { await open(libraryID) }
        return deleted
    }

    func removeMembership(_ target: SharedStudyLibrary) async -> Bool {
        await perform(target.isOwner ? "sharedLibraryDelete" : "sharedLibraryLeave", data: ["libraryID": target.id]) { data in
            guard let response = data as? [String: Any], response[target.isOwner ? "deleted" : "left"] as? Bool == true else { throw SharedLibraryError.invalidResponse }
            libraries.removeAll { $0.id == target.id }
            library = nil
            cards = []
        }
    }
}
