import Foundation
import CoreFoundation
import CryptoKit
import FirebaseAuth
import FirebaseFunctions

let MessageService = _MessageService()

final class _MessageService {
    typealias Callable = (String, [String: Any], @escaping (Result<Any, Error>) -> Void) -> Void
    private let userID: () -> String?
    private let call: Callable
    private let requests: StudyAIRequestRegistry
    private let consent: StudyAIConsentAuthorization

    init(userID: @escaping () -> String? = { Auth.auth().currentUser?.uid },
         consent: @escaping StudyAIConsentAuthorization = { try await StudyAIConsent.shared.authorize(userID: $0) },
         call: Callable? = nil, requests: StudyAIRequestRegistry? = nil) {
        self.userID = userID
        self.consent = consent
        self.requests = requests ?? (call == nil ? .shared : StudyAIRequestRegistry(memoryOnly: true))
        self.call = call ?? { endpoint, data, completion in
            let callable = Functions.functions().httpsCallable(StudyAICallableNames.serverName(for: endpoint))
            callable.timeoutInterval = 120
            callable.call(data) { result, error in
                if let error { completion(.failure(error)) }
                else if let data = result?.data { completion(.success(data)) }
                else { completion(.failure(StudyAIRequestError.emptyResponse)) }
            }
        }
    }

    func startNewRequest(endpoint: String, data: [String: Any]) throws {
        guard let uid = userID(), !uid.isEmpty else { throw StudyAIRequestError.signInRequired }
        var payload = data; payload["expectedUserID"] = uid
        try requests.removeExisting(userID: uid, endpoint: endpoint, payload: payload)
    }

    /// Existing receipts may be replayed even after the last free session was
    /// consumed. Reading this state never creates a new request or grants quota.
    func hasPendingRequest(endpoint: String, data: [String: Any]) throws -> Bool {
        guard let uid = userID(), !uid.isEmpty else { throw StudyAIRequestError.signInRequired }
        try LegacyAIRequest.validate(endpoint: endpoint, data: data)
        var payload = data; payload["expectedUserID"] = uid
        return try requests.contains(userID: uid, endpoint: endpoint, payload: payload)
    }

    func sendMessage(messages: [[String: String]], completion: @escaping (Result<String, Error>) -> Void) {
        requestContent(endpoint: "getMessages", data: ["messages": messages, "max_tokens": 2000, "model": AppConfig.aiModelID], completion: completion)
    }

    func requestContent(endpoint: String, data: [String: Any], onAuthorized: (() -> Void)? = nil, completion: @escaping (Result<String, Error>) -> Void) {
        guard let uid = userID(), !uid.isEmpty else {
            DispatchQueue.main.async { completion(.failure(StudyAIRequestError.signInRequired)) }
            return
        }
        do { try LegacyAIRequest.validate(endpoint: endpoint, data: data) }
        catch { DispatchQueue.main.async { completion(.failure(error)) }; return }
        Task { @MainActor [self] in
            do { try await consent(uid) }
            catch { completion(.failure(error)); return }
            guard userID() == uid, !AccountDeletionCoordinator.shared.isDeletionPending(userID: uid) else {
                completion(.failure(StudyAIRequestError.accountChanged)); return
            }
            var accountPayload = data
            accountPayload["expectedUserID"] = uid
            let ticket: StudyAIRequestTicket
            do { ticket = try requests.prepare(userID: uid, endpoint: endpoint, payload: accountPayload) }
            catch { completion(.failure(error)); return }
            onAuthorized?()
            var didComplete = false
            call(endpoint, ticket.identity.adding(to: accountPayload)) { [userID, requests] result in
                DispatchQueue.main.async {
                    guard !didComplete else { return }
                    didComplete = true
                    guard userID() == uid else { completion(.failure(StudyAIRequestError.accountChanged)); return }
                    let parsed = result.flatMap { value in Result { try StudyAIResponse.content(from: value) } }
                    if case .success = parsed { try? requests.complete(ticket, userID: uid) }
                    completion(parsed)
                }
            }
        }
    }
}

enum LegacyAIRequest {
    static let maximumTextBytes = 128_000
    static let supportedModels: Set<String> = ["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini", "gpt-5-mini", "gpt-5", "gpt-5.4-mini", AppConfig.aiModelID]

    static func generationPayload(message: String, system: String, maxTokens: Int) -> [String: Any] {
        ["message": message, "system": system, "max_tokens": maxTokens, "model": AppConfig.aiModelID]
    }

    static func grammarPayload(message: String) -> [String: Any] {
        ["message": message, "max_tokens": 3000, "model": AppConfig.aiModelID]
    }

    static func validate(endpoint: String, data: [String: Any]) throws {
        guard ["getData", "getDataGrammar", "getMessages"].contains(endpoint),
              let number = data["max_tokens"] as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID(),
              number.doubleValue == Double(number.intValue), (1...12_000).contains(number.intValue) else {
            throw StudyAIRequestError.invalidRequest
        }
        if endpoint != "getDataGrammar" || data["model"] != nil {
            guard let model = data["model"] as? String, supportedModels.contains(model) else { throw StudyAIRequestError.invalidRequest }
        }
        var texts: [String] = []
        if endpoint == "getMessages" {
            guard let messages = data["messages"] as? [[String: String]], (1...24).contains(messages.count),
                  messages.allSatisfy({ ["system", "user", "assistant"].contains($0["role"] ?? "") }) else { throw StudyAIRequestError.invalidRequest }
            texts = try messages.map { message in
                guard let content = message["content"], !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw StudyAIRequestError.invalidRequest }
                return content
            }
        } else {
            guard let message = data["message"] as? String, !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw StudyAIRequestError.invalidRequest }
            texts = [message]
            if let system = data["system"] as? String { texts.append(system) }
        }
        guard texts.allSatisfy({ !$0.unicodeScalars.contains(where: { $0.value == 0 }) }),
              texts.reduce(0, { $0 + $1.utf8.count }) <= maximumTextBytes else { throw StudyAIRequestError.invalidRequest }
    }
}

enum StudyAIResponse {
    static func content(from data: Any?) throws -> String {
        guard let payload = data as? [String: Any], let info = payload["info"] as? [String: Any],
              let content = info["content"] as? String,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw StudyAIRequestError.emptyResponse }
        guard content.utf8.count <= 256_000, !content.unicodeScalars.contains(where: { $0.value == 0 }) else { throw StudyAIRequestError.invalidResponse }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum StudyAIRequestError: LocalizedError, Equatable {
    case emptyResponse, invalidResponse, invalidRequest, signInRequired, accountChanged, retryStorageUnavailable, aiPermissionDeclined, aiPermissionUnavailable
    var errorDescription: String? {
        switch self {
        case .emptyResponse: return "The study assistant returned an empty response. Please try again."
        case .invalidResponse: return "The study assistant returned an unusable response. Your input is still here; try again."
        case .invalidRequest: return "This request is too large or uses an unsupported setting. Shorten the material and try again."
        case .signInRequired: return "Sign in before creating study material."
        case .accountChanged: return "Your account changed. Reopen this study tool to continue."
        case .retryStorageUnavailable: return "The request receipt could not be stored safely. Free some device space and try again before starting another AI request."
        case .aiPermissionDeclined: return "Nothing was sent to OpenAI. Your input is still here. You can allow AI processing when you’re ready, or continue with reading and practice."
        case .aiPermissionUnavailable: return "The AI permission prompt couldn't open. Nothing was sent. Close the current dialog and try again."
        }
    }
}


struct StudyAIRequestIdentity: Codable, Equatable {
    let requestID: String
    let requestCreatedAt: Double
    init(requestID: String = UUID().uuidString, date: Date = Date()) {
        self.requestID = requestID
        self.requestCreatedAt = floor(date.timeIntervalSince1970 * 1000)
    }
    func adding(to payload: [String: Any]) -> [String: Any] {
        var result = payload
        result["requestID"] = requestID
        result["requestCreatedAt"] = requestCreatedAt
        return result
    }
}

struct StudyAIRequestTicket {
    let fingerprint: String
    let identity: StudyAIRequestIdentity
    let isRetry: Bool
}

/// Only account/payload hashes and request receipts are retained. No prompts,
/// notes, photos, answers, or provider responses are written by this registry.
final class StudyAIRequestRegistry {
    static let shared = StudyAIRequestRegistry()
    private let directory: URL
    private let memoryOnly: Bool
    private let lock = NSLock()
    private var memory: [String: [String: StudyAIRequestIdentity]] = [:]
    init(directory: URL? = nil, memoryOnly: Bool = false) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("StudyAIRequestReceipts", isDirectory: true)
        self.memoryOnly = memoryOnly
    }
    func prepare(userID: String, endpoint: String, payload: [String: Any]) throws -> StudyAIRequestTicket {
        guard !userID.isEmpty else { throw StudyAIRequestError.signInRequired }
        let fingerprint = try Self.fingerprint(endpoint: endpoint, payload: payload)
        lock.lock(); defer { lock.unlock() }
        var receipts = try read(userID: userID)
        if let identity = receipts[fingerprint] { return StudyAIRequestTicket(fingerprint: fingerprint, identity: identity, isRetry: true) }
        guard receipts.count < 256 else { throw StudyAIRequestError.retryStorageUnavailable }
        let identity = StudyAIRequestIdentity()
        receipts[fingerprint] = identity
        try write(receipts, userID: userID)
        return StudyAIRequestTicket(fingerprint: fingerprint, identity: identity, isRetry: false)
    }
    func contains(userID: String, endpoint: String, payload: [String: Any]) throws -> Bool {
        guard !userID.isEmpty else { throw StudyAIRequestError.signInRequired }
        let fingerprint = try Self.fingerprint(endpoint: endpoint, payload: payload)
        lock.lock(); defer { lock.unlock() }
        return try read(userID: userID)[fingerprint] != nil
    }
    func removeExisting(userID: String, endpoint: String, payload: [String: Any]) throws {
        let fingerprint = try Self.fingerprint(endpoint: endpoint, payload: payload)
        lock.lock(); defer { lock.unlock() }
        var receipts = try read(userID: userID)
        guard receipts.removeValue(forKey: fingerprint) != nil else { return }
        try write(receipts, userID: userID)
    }
    func complete(_ ticket: StudyAIRequestTicket, userID: String) throws {
        lock.lock(); defer { lock.unlock() }
        var receipts = try read(userID: userID)
        guard receipts[ticket.fingerprint]?.requestID == ticket.identity.requestID else { return }
        receipts.removeValue(forKey: ticket.fingerprint)
        try write(receipts, userID: userID)
    }
    func erase(userID: String) throws {
        lock.lock(); defer { lock.unlock() }
        let url = file(userID: userID)
        if !memoryOnly, FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        memory.removeValue(forKey: userID)
    }
    private func file(userID: String) -> URL { directory.appendingPathComponent(Self.hash(Data(userID.utf8))).appendingPathExtension("json") }
    private static func fingerprint(endpoint: String, payload: [String: Any]) throws -> String {
        var raw = payload
        raw.removeValue(forKey: "requestID")
        raw.removeValue(forKey: "requestCreatedAt")
        return hash(try JSONSerialization.data(withJSONObject: ["endpoint": endpoint, "payload": raw], options: [.sortedKeys]))
    }
    private static func hash(_ value: Data) -> String { SHA256.hash(data: value).map { String(format: "%02x", $0) }.joined() }
    private func read(userID: String) throws -> [String: StudyAIRequestIdentity] {
        if let existing = memory[userID] { return existing }
        let url = file(userID: userID)
        guard !memoryOnly, FileManager.default.fileExists(atPath: url.path) else { return [:] }
        do {
            guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 100_000 else { throw StudyAIRequestError.retryStorageUnavailable }
            let data = try Data(contentsOf: url)
            let value = try JSONDecoder().decode([String: StudyAIRequestIdentity].self, from: data)
            guard value.count <= 256, value.allSatisfy({ $0.key.count == 64 && UUID(uuidString: $0.value.requestID) != nil && $0.value.requestCreatedAt.isFinite && $0.value.requestCreatedAt >= 0 }) else { throw StudyAIRequestError.retryStorageUnavailable }
            memory[userID] = value
            return value
        } catch { throw StudyAIRequestError.retryStorageUnavailable }
    }
    private func write(_ receipts: [String: StudyAIRequestIdentity], userID: String) throws {
        do {
            if !memoryOnly {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                var location = directory
                var options = URLResourceValues(); options.isExcludedFromBackup = true
                try location.setResourceValues(options)
                try JSONEncoder().encode(receipts).write(to: file(userID: userID), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
            memory[userID] = receipts
        } catch { throw StudyAIRequestError.retryStorageUnavailable }
    }
}

/// Callable error text is deliberately limited to known lifecycle/quota cases.
/// Provider payloads and internal backend details are never shown as study text.
enum StudyAIErrorMessage {
    static func message(for error: Error) -> String? {
        if let error = error as? StudyAIRequestError { return error.localizedDescription }
        let value = error as NSError
        guard value.domain == FunctionsErrorDomain, let code = FunctionsErrorCode(rawValue: value.code) else { return nil }
        let details = value.userInfo[FunctionsErrorDetailsKey] as? [String: Any] ?? [:]
        let reset: String
        if let milliseconds = details["resetAt"] as? Double, milliseconds.isFinite, milliseconds > 0 {
            reset = " Resets " + Date(timeIntervalSince1970: milliseconds / 1000).formatted(date: .abbreviated, time: .shortened) + "."
        } else { reset = " Check your daily allowance and try again later." }
        switch details["reason"] as? String {
        case "account_changed": return StudyAIRequestError.accountChanged.localizedDescription
        case "request_expired": return "This request's retry window has ended. Start a new request only if you want to use another study session."
        case "request_identity_required": return "Update the app before starting another study request."
        case "provider_rejected": return "The AI service declined this request. This receipt will not send it again. Wait a moment, then use Start new request if you still want another study session."
        case "request_payload_conflict": return "This retry no longer matches the original request. Start a new request to use the edited material."
        case "request_result_expired": return "The original reply is no longer retained. Start a new request only if you want to use another study session."
        case "request_outcome_unknown": return "The earlier request may have used your allowance, but its result could not be confirmed. It will not be sent again automatically. Start a new request only if you want another study session."
        case "request_in_progress": return "Your earlier request is still running. Wait a few seconds, then retry to retrieve its result without starting another generation."
        case "request_rate": return "Please wait a minute before sending another study request. Your input is still here."
        case "concurrent_requests": return "Two study requests are already running. Wait for one to finish, then retry."
        case "response_incomplete": return "The AI response did not finish. Start a new, smaller request if you want another study session."
        case "invalid_response": return "The AI returned an unusable answer. Start a new request only if you want to use another study session."
        default: break
        }
        switch code {
        case .resourceExhausted: return "This request exceeds your remaining daily study allowance or AI budget." + reset + " Your saved material remains available."
        case .alreadyExists, .aborted: return "This request is still being processed. Retry shortly to retrieve its result without another generation."
        default: return nil
        }
    }
}


enum StudyAICallableNames {
    static func serverName(for logicalName: String) -> String {
        ["getData", "getMessages", "getDataWithImage", "getDataGrammar", "generateStudyPlan"].contains(logicalName) ? logicalName + "V2" : logicalName
    }
}
