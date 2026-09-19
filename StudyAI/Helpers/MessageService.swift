import Foundation
import CoreFoundation
import FirebaseAuth
import FirebaseFunctions

let MessageService = _MessageService()

final class _MessageService {
    typealias Callable = (String, [String: Any], @escaping (Result<Any, Error>) -> Void) -> Void
    private let userID: () -> String?
    private let call: Callable

    init(userID: @escaping () -> String? = { Auth.auth().currentUser?.uid }, call: Callable? = nil) {
        self.userID = userID
        self.call = call ?? { endpoint, data, completion in
            let callable = Functions.functions().httpsCallable(endpoint)
            callable.timeoutInterval = 120
            callable.call(data) { result, error in
                if let error { completion(.failure(error)) }
                else if let data = result?.data { completion(.success(data)) }
                else { completion(.failure(StudyAIRequestError.emptyResponse)) }
            }
        }
    }

    func sendMessage(messages: [[String: String]], completion: @escaping (Result<String, Error>) -> Void) {
        requestContent(endpoint: "getMessages", data: ["messages": messages, "max_tokens": 2000, "model": "gpt-4.1-mini"], completion: completion)
    }

    func requestContent(endpoint: String, data: [String: Any], completion: @escaping (Result<String, Error>) -> Void) {
        guard let uid = userID(), !uid.isEmpty else {
            DispatchQueue.main.async { completion(.failure(StudyAIRequestError.signInRequired)) }
            return
        }
        do { try LegacyAIRequest.validate(endpoint: endpoint, data: data) }
        catch { DispatchQueue.main.async { completion(.failure(error)) }; return }
        var didComplete = false
        call(endpoint, data) { [userID] result in
            DispatchQueue.main.async {
                guard !didComplete else { return }
                didComplete = true
                guard userID() == uid else { completion(.failure(StudyAIRequestError.accountChanged)); return }
                completion(result.flatMap { value in Result { try StudyAIResponse.content(from: value) } })
            }
        }
    }
}

enum LegacyAIRequest {
    static let maximumTextBytes = 128_000
    static let supportedModels: Set<String> = ["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini", "gpt-5-mini", "gpt-5"]

    static func validate(endpoint: String, data: [String: Any]) throws {
        guard ["getData", "getDataGrammar", "getMessages"].contains(endpoint),
              let number = data["max_tokens"] as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID(),
              number.doubleValue == Double(number.intValue), (1...12_000).contains(number.intValue) else {
            throw StudyAIRequestError.invalidRequest
        }
        if endpoint != "getDataGrammar" {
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
    case emptyResponse, invalidResponse, invalidRequest, signInRequired, accountChanged
    var errorDescription: String? {
        switch self {
        case .emptyResponse: return "The study assistant returned an empty response. Please try again."
        case .invalidResponse: return "The study assistant returned an unusable response. Your input is still here; try again."
        case .invalidRequest: return "This request is too large or uses an unsupported setting. Shorten the material and try again."
        case .signInRequired: return "Sign in before creating study material."
        case .accountChanged: return "Your account changed. Reopen this study tool to continue."
        }
    }
}
