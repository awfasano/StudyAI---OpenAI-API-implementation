import Foundation
import Combine
import FirebaseFunctions

struct PublicStudyPackSummary: Codable, Equatable, Identifiable {
    let id: String
    let version: Int
    let courseID: String
    let title: String
    let summary: String
    let cardCount: Int
    let questionCount: Int
    let updatedAt: Double

    var courseTitle: String { APStudyCatalog.course(id: courseID)?.title ?? "AP practice" }
    var cacheKey: String { "\(id):\(version)" }

    func validate() throws {
        guard PublicStudyValidation.validID(id), (1...1_000_000_000).contains(version),
              APStudyCatalog.course(id: courseID) != nil, (0...50).contains(cardCount),
              (0...20).contains(questionCount), PublicStudyValidation.validTimestamp(updatedAt)
        else { throw PublicStudyLibraryError.invalidResponse }
        try PublicStudyValidation.text(title, maximum: 120)
        try PublicStudyValidation.text(summary, maximum: 500)
    }
}

struct PublicStudyManifest: Codable, Equatable {
    let schemaVersion: Int
    let version: Int
    let updatedAt: Double
    let packs: [PublicStudyPackSummary]

    func validate() throws {
        guard schemaVersion == 1, (0...1_000_000_000).contains(version),
              PublicStudyValidation.validTimestamp(updatedAt), packs.count <= 100,
              Set(packs.map(\.id)).count == packs.count,
              version != 0 || (packs.isEmpty && updatedAt == 0),
              packs.allSatisfy({ $0.updatedAt <= updatedAt }) else { throw PublicStudyLibraryError.invalidResponse }
        for summary in packs { try summary.validate() }
        guard try PublicStudyValidation.encode(self).count <= PublicStudyValidation.manifestBytes else {
            throw PublicStudyLibraryError.invalidResponse
        }
    }
}

struct PublicStudyPack: Codable, Equatable, Identifiable {
    let schemaVersion: Int
    let id: String
    let version: Int
    let courseID: String
    let summary: String
    let updatedAt: Double
    let content: SharedPackContent

    var catalogSummary: PublicStudyPackSummary {
        PublicStudyPackSummary(id: id, version: version, courseID: courseID, title: content.title,
                              summary: summary, cardCount: content.cards.count,
                              questionCount: content.questions.count, updatedAt: updatedAt)
    }
    private var progressPrefix: String { "public-pack:\(id):v\(version)" }
    var practiceCards: [StudyPracticeCard] {
        content.cards.map { StudyPracticeCard(id: "\(progressPrefix):card:\($0.id.lowercased())", question: $0.question, answer: $0.answer) }
    }
    var practiceTest: APPracticeTest {
        APPracticeTest(id: progressPrefix, title: content.title, courseID: courseID, summary: summary,
                       questions: content.questions.map {
            APTestQuestion(id: "\(progressPrefix):question:\($0.id.lowercased())", unitNumber: 0,
                           prompt: $0.prompt, options: $0.options, correctOptionIndex: $0.correctOptionIndex,
                           explanation: $0.explanation)
        })
    }
    var chatContext: StudyMaterialContext {
        let cards = content.cards.enumerated().map { "Card \($0.offset + 1)\n\($0.element.question)\n\($0.element.answer)" }
        let questions = content.questions.enumerated().map { index, question in
            let options = question.options.enumerated().map { "\(["A", "B", "C", "D"][$0.offset]). \($0.element)" }.joined(separator: "\n")
            return "Question \(index + 1)\n\(question.prompt)\n\(options)\nCorrect answer: \(["A", "B", "C", "D"][question.correctOptionIndex])\n\(question.explanation)"
        }
        return StudyMaterialContext(id: progressPrefix, title: content.title,
                                    body: ([content.notes] + cards + questions).joined(separator: "\n\n"),
                                    sourceLabel: "AIcademy public library · Version \(version)")
    }

    func validate(matching expected: PublicStudyPackSummary? = nil) throws {
        guard schemaVersion == 1 else { throw PublicStudyLibraryError.invalidResponse }
        try catalogSummary.validate()
        do { try content.validate() } catch { throw PublicStudyLibraryError.invalidResponse }
        guard try PublicStudyValidation.encode(self).count <= PublicStudyValidation.packBytes,
              expected == nil || expected == catalogSummary else { throw PublicStudyLibraryError.invalidResponse }
    }
}

enum PublicStudyValidation {
    static let manifestBytes = 300_000
    static let packBytes = 90_000
    static let cacheBytes = manifestBytes + 20 * packBytes + 1_000

    /// Match JSON.stringify wire sizes; slash escaping must not shrink the accepted content budget.
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    static func validID(_ value: String) -> Bool {
        guard (1...80).contains(value.utf8.count),
              let match = value.range(of: "^[a-z0-9]+(?:-[a-z0-9]+)*$", options: .regularExpression) else { return false }
        return match == value.startIndex..<value.endIndex
    }
    static func validTimestamp(_ value: Double) -> Bool {
        value.isFinite && value >= 0 && value <= 9_007_199_254_740_991 && value.rounded() == value
    }
    static func text(_ value: String, maximum: Int) throws {
        guard value.unicodeScalars.count <= maximum, value.utf8.count <= maximum * 4 else { throw PublicStudyLibraryError.invalidResponse }
        do { try SharedPackContent.validateText(value, max: maximum) }
        catch { throw PublicStudyLibraryError.invalidResponse }
    }
    static func decode<T: Decodable>(_ type: T.Type, value: Any, maximumBytes: Int) throws -> T {
        guard JSONSerialization.isValidJSONObject(value) else { throw PublicStudyLibraryError.invalidResponse }
        do {
            let data = try JSONSerialization.data(withJSONObject: value, options: [.withoutEscapingSlashes])
            guard data.count <= maximumBytes else { throw PublicStudyLibraryError.invalidResponse }
            return try JSONDecoder().decode(type, from: data)
        } catch { throw PublicStudyLibraryError.invalidResponse }
    }
}

/// Public content only. Never stores accounts, private libraries, or chat history.
struct PublicStudyLibrarySnapshot: Codable, Equatable {
    let schemaVersion: Int
    let manifest: PublicStudyManifest
    /// Oldest opened pack first. Opening successfully moves the pack to the end.
    let packs: [PublicStudyPack]

    func validate() throws {
        guard schemaVersion == 1, packs.count <= 20, Set(packs.map(\.id)).count == packs.count else {
            throw PublicStudyLibraryError.invalidCache
        }
        try manifest.validate()
        for pack in packs {
            guard let summary = manifest.packs.first(where: { $0.id == pack.id }) else { throw PublicStudyLibraryError.invalidCache }
            try pack.validate(matching: summary)
        }
        guard try PublicStudyValidation.encode(self).count <= PublicStudyValidation.cacheBytes else { throw PublicStudyLibraryError.invalidCache }
    }
}

protocol PublicStudyLibraryCaching {
    func load() throws -> Data?
    func save(_ data: Data) throws
    func clear() throws
}

struct PublicStudyLibraryFileCache: PublicStudyLibraryCaching {
    let fileURL: URL

    init(directory: URL? = nil) {
        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PublicStudyLibrary", isDirectory: true)
        fileURL = base.appendingPathComponent("catalog-v1.json")
    }
    func load() throws -> Data? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        let size = try fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max
        guard size <= PublicStudyValidation.cacheBytes else { throw PublicStudyLibraryError.invalidCache }
        let data = try Data(contentsOf: fileURL)
        guard data.count <= PublicStudyValidation.cacheBytes else { throw PublicStudyLibraryError.invalidCache }
        return data
    }
    func save(_ data: Data) throws {
        guard data.count <= PublicStudyValidation.cacheBytes else { throw PublicStudyLibraryError.invalidCache }
        let snapshot = try JSONDecoder().decode(PublicStudyLibrarySnapshot.self, from: data)
        try snapshot.validate()
        var directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    func clear() throws {
        if FileManager.default.fileExists(atPath: fileURL.path) { try FileManager.default.removeItem(at: fileURL) }
    }
}

enum PublicStudyLibraryError: LocalizedError {
    case invalidResponse, invalidCache, notCurrent
    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "This public library response couldn't be read. Refresh the library and try again."
        case .invalidCache: return "The saved public library couldn't be read. Connect to the internet and refresh it."
        case .notCurrent: return "This pack changed or is no longer published. Refresh the public library before opening it."
        }
    }
    static func allowsOfflineFallback(_ error: Error) -> Bool {
        let value = error as NSError
        if value.domain == FunctionsErrorDomain {
            return [FunctionsErrorCode.unavailable.rawValue, FunctionsErrorCode.deadlineExceeded.rawValue].contains(value.code)
        }
        if value.domain == NSURLErrorDomain {
            return [NSURLErrorNotConnectedToInternet, NSURLErrorTimedOut, NSURLErrorNetworkConnectionLost,
                    NSURLErrorCannotConnectToHost, NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed,
                    NSURLErrorInternationalRoamingOff, NSURLErrorDataNotAllowed].contains(value.code)
        }
        return false
    }
    static func message(_ error: Error) -> String {
        if let error = error as? PublicStudyLibraryError { return error.localizedDescription }
        let value = error as NSError
        if value.domain == FunctionsErrorDomain,
           [FunctionsErrorCode.notFound.rawValue, FunctionsErrorCode.failedPrecondition.rawValue].contains(value.code) {
            return PublicStudyLibraryError.notCurrent.localizedDescription
        }
        if allowsOfflineFallback(error) { return "Couldn't connect to the public library. Check your connection and try again." }
        return "This public pack isn't available right now. Refresh the library and try again."
    }
}

/// Public callables intentionally have no sign-in guard. Chat and personal
/// progress retain their own existing account boundaries outside this store.
@MainActor final class PublicStudyLibraryStore: ObservableObject {
    @Published private(set) var manifest: PublicStudyManifest?
    @Published private(set) var summaries: [PublicStudyPackSummary] = []
    @Published private(set) var pack: PublicStudyPack?
    @Published private(set) var isLoading = false
    @Published private(set) var isUsingCachedManifest = false
    @Published private(set) var isUsingCachedPack = false
    @Published var errorMessage: String?
    @Published private var cachedPacks: [PublicStudyPack] = []
    private let client: SharedLibraryCalling
    private let cache: PublicStudyLibraryCaching
    private var generation = 0

    init(client: SharedLibraryCalling = FirebaseSharedLibraryClient(),
         cache: PublicStudyLibraryCaching = PublicStudyLibraryFileCache()) {
        self.client = client; self.cache = cache
        do {
            if let data = try cache.load() {
                guard data.count <= PublicStudyValidation.cacheBytes else { throw PublicStudyLibraryError.invalidCache }
                let saved = try JSONDecoder().decode(PublicStudyLibrarySnapshot.self, from: data)
                try saved.validate()
                manifest = saved.manifest; summaries = saved.manifest.packs; cachedPacks = saved.packs
                isUsingCachedManifest = true
            }
        } catch {
            try? cache.clear()
            errorMessage = PublicStudyLibraryError.invalidCache.localizedDescription
        }
    }

    func isAvailableOffline(_ summary: PublicStudyPackSummary) -> Bool {
        summaries.contains(summary) && cachedPacks.contains { $0.catalogSummary == summary }
    }
    func cancelPending() { generation += 1; isLoading = false }

    func refresh() async {
        guard !isLoading, !Task.isCancelled else { return }
        let token = generation
        isLoading = true; errorMessage = nil
        reconcileCache()
        let baseline = manifest
        defer { if token == generation { isLoading = false } }
        do {
            let response = try await client.call("publicStudyLibraryList", data: [:])
            guard token == generation, !Task.isCancelled else { return }
            let updated = try PublicStudyValidation.decode(PublicStudyManifest.self, value: response, maximumBytes: PublicStudyValidation.manifestBytes)
            try updated.validate()
            // Other library views share this public file. Re-read after the
            // await so an older response cannot revive a withdrawn catalog.
            reconcileCache()
            if let current = manifest {
                let resetAgainstSameCatalog = updated.version == 0 && current == baseline
                let newer = updated.version > current.version && (current.version != 0 || current == baseline)
                guard updated == current || resetAgainstSameCatalog || newer else {
                    throw PublicStudyLibraryError.notCurrent
                }
            }
            manifest = updated; summaries = updated.packs; isUsingCachedManifest = false
            let retained = cachedPacks.filter { updated.packs.contains($0.catalogSummary) }
            if let opened = pack, !updated.packs.contains(opened.catalogSummary) { pack = nil; isUsingCachedPack = false }
            persist(retained)
        } catch {
            guard token == generation, !Task.isCancelled else { return }
            isUsingCachedManifest = manifest != nil
            errorMessage = PublicStudyLibraryError.message(error)
        }
    }

    func open(_ summary: PublicStudyPackSummary) async {
        guard !isLoading, !Task.isCancelled else { return }
        pack = nil; isUsingCachedPack = false; errorMessage = nil
        reconcileCache()
        guard summaries.contains(summary) else {
            errorMessage = PublicStudyLibraryError.notCurrent.localizedDescription
            return
        }
        let token = generation
        isLoading = true
        defer { if token == generation { isLoading = false } }
        do {
            let response = try await client.call("publicStudyPackGet", data: ["packID": summary.id, "version": summary.version])
            guard token == generation, !Task.isCancelled else { return }
            struct Response: Decodable { let pack: PublicStudyPack }
            let opened = try PublicStudyValidation.decode(Response.self, value: response, maximumBytes: PublicStudyValidation.packBytes).pack
            try opened.validate(matching: summary)
            reconcileCache()
            guard summaries.contains(summary) else { throw PublicStudyLibraryError.notCurrent }
            pack = opened
            let recent = cachedPacks.filter { $0.id != opened.id } + [opened]
            persist(Array(recent.suffix(20)))
        } catch {
            guard token == generation, !Task.isCancelled else { return }
            reconcileCache()
            if PublicStudyLibraryError.allowsOfflineFallback(error),
               summaries.contains(summary),
               let saved = cachedPacks.first(where: { $0.catalogSummary == summary }) {
                pack = saved; isUsingCachedPack = true
                errorMessage = "Showing a saved offline copy. Connect and refresh to check for updates."
            } else {
                // A denied, missing, malformed or stale response must never be
                // disguised as success by falling back to a saved pack.
                if !PublicStudyLibraryError.allowsOfflineFallback(error) {
                    persist(cachedPacks.filter { $0.catalogSummary.cacheKey != summary.cacheKey })
                }
                let cacheWarning = errorMessage
                errorMessage = PublicStudyLibraryError.message(error) + (cacheWarning.map { " " + $0 } ?? "")
            }
        }
    }

    /// All store operations run on MainActor; reading/merging/writing the
    /// synchronous file cache has no suspension point between these steps.
    /// This coordinates multiple open library views without account coupling.
    private func reconcileCache() {
        do {
            guard let data = try cache.load() else { cachedPacks = []; return }
            guard data.count <= PublicStudyValidation.cacheBytes else { throw PublicStudyLibraryError.invalidCache }
            let snapshot = try JSONDecoder().decode(PublicStudyLibrarySnapshot.self, from: data)
            try snapshot.validate()
            if manifest != snapshot.manifest {
                manifest = snapshot.manifest; summaries = snapshot.manifest.packs
                isUsingCachedManifest = true
                if let opened = pack, !summaries.contains(opened.catalogSummary) { pack = nil; isUsingCachedPack = false }
            }
            cachedPacks = snapshot.packs
        } catch {
            cachedPacks = []
            try? cache.clear()
            errorMessage = PublicStudyLibraryError.invalidCache.localizedDescription
        }
    }

    private func persist(_ packs: [PublicStudyPack]) {
        guard let manifest else { return }
        do {
            let snapshot = PublicStudyLibrarySnapshot(schemaVersion: 1, manifest: manifest, packs: packs)
            try snapshot.validate()
            try cache.save(PublicStudyValidation.encode(snapshot))
            cachedPacks = packs
        } catch {
            // Forget availability claims when saving fails. Removing the old
            // snapshot also prevents known withdrawn versions surviving restart.
            cachedPacks = []
            do { try cache.clear() }
            catch { errorMessage = "The public library opened, but its offline cache couldn't be updated or cleared. Refresh online before relying on saved packs."; return }
            errorMessage = "The public library opened, but couldn't be saved for offline use."
        }
    }
}

#if DEBUG
/// Clearly labeled UI previews use this deterministic public-data fixture only.
/// It follows the production decoder and cache validators and never calls Firebase.
enum PublicStudyLibraryPreview {
    @MainActor static func store() -> PublicStudyLibraryStore {
        PublicStudyLibraryStore(client: Client(), cache: Cache())
    }
    private static var pack: PublicStudyPack {
        var content = SharedPackContent()
        content.title = "Derivative warm-up"
        content.notes = "For a power x^n, the derivative is n times x^(n−1). A constant has derivative zero."
        content.cards = [
            SharedPackCard(id: "11111111-1111-4111-8111-111111111111", question: "Differentiate x².", answer: "2x."),
            SharedPackCard(id: "22222222-2222-4222-8222-222222222222", question: "Differentiate the constant 7.", answer: "0.")
        ]
        content.questions = [
            SharedPackQuestion(id: "33333333-3333-4333-8333-333333333333", prompt: "What is the derivative of x³?", options: ["3x²", "x²", "3x³", "x⁴/4"], correctOptionIndex: 0, explanation: "Apply the power rule: multiply by 3 and reduce the exponent by 1."),
            SharedPackQuestion(id: "44444444-4444-4444-8444-444444444444", prompt: "What is the derivative of 5x + 2?", options: ["5", "5x", "7", "2"], correctOptionIndex: 0, explanation: "The derivative of 5x is 5, and the derivative of the constant 2 is 0.")
        ]
        return PublicStudyPack(schemaVersion: 1, id: "ap-calculus-derivatives", version: 1, courseID: "ap-calculus-ab",
                               summary: "Practice the power rule and constant derivatives.", updatedAt: 1_800_000_000_000, content: content)
    }
    private struct Client: SharedLibraryCalling {
        func call(_ name: String, data: [String: Any]) async throws -> Any {
            let pack = PublicStudyLibraryPreview.pack
            if name == "publicStudyLibraryList" {
                let manifest = PublicStudyManifest(schemaVersion: 1, version: 1, updatedAt: pack.updatedAt, packs: [pack.catalogSummary])
                return try JSONSerialization.jsonObject(with: PublicStudyValidation.encode(manifest))
            }
            guard name == "publicStudyPackGet", data["packID"] as? String == pack.id,
                  data["version"] as? Int == pack.version else { throw PublicStudyLibraryError.notCurrent }
            return ["pack": try JSONSerialization.jsonObject(with: PublicStudyValidation.encode(pack))]
        }
    }
    private final class Cache: PublicStudyLibraryCaching {
        private var data: Data?
        func load() throws -> Data? { data }
        func save(_ data: Data) throws { self.data = data }
        func clear() throws { data = nil }
    }
}
#endif
