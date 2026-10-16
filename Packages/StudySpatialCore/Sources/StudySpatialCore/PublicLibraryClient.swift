import Foundation

/// Implements only the two anonymous, read-only public callable endpoints.
/// No Firebase SDK, account token, private material, or AI generation is involved.
public struct PublicLibraryClient: Sendable {
    public static let productionBaseURL = URL(string: "https://us-central1-studyai-a9aaf.cloudfunctions.net")!
    private let baseURL: URL
    private let session: URLSession

    public init(baseURL: URL = PublicLibraryClient.productionBaseURL, session: URLSession = .shared) {
        self.baseURL = baseURL; self.session = session
    }

    public func fetchManifest() async throws -> StudyManifest {
        let value = try await call("publicStudyLibraryList", payload: [:], maximumBytes: LibraryValidation.manifestBytes)
        do {
            let data = try LibraryValidation.rawData(value, maximum: LibraryValidation.manifestBytes)
            return try JSONDecoder().decode(StudyManifest.self, from: data)
        } catch { throw PublicLibraryError.invalidResponse }
    }

    public func fetchPack(summary: StudyPackSummary) async throws -> StudyPack {
        try summary.validate()
        let value = try await call("publicStudyPackGet", payload: ["packID": summary.id, "version": summary.version],
                                   maximumBytes: LibraryValidation.packBytes)
        do {
            _ = try LibraryValidation.rawData(value, maximum: LibraryValidation.packBytes)
            guard let result = value as? [String: Any], let rawPack = result["pack"] else { throw PublicLibraryError.invalidResponse }
            let data = try LibraryValidation.rawPack(rawPack)
            let pack = try JSONDecoder().decode(StudyPack.self, from: data)
            try pack.validate(matching: summary)
            return pack
        } catch let error as PublicLibraryError { throw error }
        catch { throw PublicLibraryError.invalidResponse }
    }

    private func call(_ name: String, payload: [String: Any], maximumBytes: Int) async throws -> Any {
        try Task.checkCancellation()
        guard baseURL.scheme == "https", baseURL.host != nil, baseURL.user == nil, baseURL.password == nil,
              baseURL.query == nil, baseURL.fragment == nil else { throw PublicLibraryError.invalidConfiguration }
        let data = try LibraryValidation.rawData(payload, maximum: 1_024)
        let object = try JSONSerialization.jsonObject(with: data)
        var request = URLRequest(url: baseURL.appendingPathComponent(name))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["data": object])
        request.timeoutInterval = 30
        request.cachePolicy = .reloadIgnoringLocalCacheData
        // The callable envelope is small; the result has a separate strict bound.
        let wireLimit = maximumBytes + 1_024
        let responseData: Data
        let status: Int
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse,
                  response.expectedContentLength <= Int64(wireLimit) else { throw PublicLibraryError.invalidResponse }
            status = http.statusCode
            var received = Data()
            for try await byte in bytes {
                try Task.checkCancellation()
                guard received.count < wireLimit else { throw PublicLibraryError.invalidResponse }
                received.append(byte)
            }
            responseData = received
        } catch {
            if error is CancellationError || Task.isCancelled || (error as? URLError)?.code == .cancelled {
                throw CancellationError()
            }
            if let error = error as? PublicLibraryError { throw error }
            if let error = error as? URLError, Self.offlineCodes.contains(error.code) { throw PublicLibraryError.connectivity }
            throw PublicLibraryError.serverRejected
        }
        try Task.checkCancellation()
        guard let envelope = (try? JSONSerialization.jsonObject(with: responseData)) as? [String: Any] else {
            throw status == 200 ? PublicLibraryError.invalidResponse : PublicLibraryError.serverRejected
        }
        // A callable error always takes precedence, even on an HTTP 200 response.
        if let failure = envelope["error"] {
            guard let failure = failure as? [String: Any], let code = failure["status"] as? String else {
                throw PublicLibraryError.invalidResponse
            }
            switch code {
            case "NOT_FOUND", "FAILED_PRECONDITION": throw PublicLibraryError.notCurrent
            case "UNAVAILABLE", "DEADLINE_EXCEEDED": throw PublicLibraryError.unavailable
            case "UNAUTHENTICATED", "PERMISSION_DENIED": throw PublicLibraryError.accessDenied
            default: throw PublicLibraryError.serverRejected
            }
        }
        guard status == 200, let result = envelope["result"] else { throw PublicLibraryError.invalidResponse }
        return result
    }

    private static let offlineCodes: Set<URLError.Code> = [
        .notConnectedToInternet, .timedOut, .networkConnectionLost, .cannotConnectToHost,
        .cannotFindHost, .dnsLookupFailed, .internationalRoamingOff, .dataNotAllowed
    ]
}
