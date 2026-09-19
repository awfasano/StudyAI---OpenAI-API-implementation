import Foundation
import FirebaseFunctions

let MessageService = _MessageService()

final class _MessageService {
    func sendMessage(messages: [[String: String]], completion: @escaping (Result<String, Error>) -> Void) {
        let data: [String: Any] = [
            "messages": messages,
            "max_tokens": 2000,
            "model": "gpt-4",
        ]

        requestContent(endpoint: "getMessages", data: data, completion: completion)
    }

    /// Every callable path completes, including successful HTTP calls with an invalid payload.
    func requestContent(endpoint: String, data: [String: Any], completion: @escaping (Result<String, Error>) -> Void) {
        let callable = Functions.functions().httpsCallable(endpoint)
        // Firebase expresses this timeout in seconds, not milliseconds.
        callable.timeoutInterval = 120
        callable.call(data) { result, error in
            let response: Result<String, Error>
            if let error {
                response = .failure(error)
            } else {
                response = Result { try StudyAIResponse.content(from: result?.data) }
            }
            DispatchQueue.main.async {
                completion(response)
            }
        }
    }
}

enum StudyAIResponse {
    static func content(from data: Any?) throws -> String {
        guard let payload = data as? [String: Any],
              let info = payload["info"] as? [String: Any],
              let content = info["content"] as? String,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw StudyAIRequestError.emptyResponse
        }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum StudyAIRequestError: LocalizedError {
    case emptyResponse

    var errorDescription: String? {
        "The study assistant returned an empty response. Please try again."
    }
}
