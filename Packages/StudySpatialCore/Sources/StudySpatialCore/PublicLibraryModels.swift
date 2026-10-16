import Foundation

/// The public catalog deliberately contains no account or sharing metadata.
public struct StudyManifest: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let version: Int
    public let updatedAt: Double
    public let packs: [StudyPackSummary]

    public init(schemaVersion: Int = 1, version: Int, updatedAt: Double, packs: [StudyPackSummary]) {
        self.schemaVersion = schemaVersion; self.version = version
        self.updatedAt = updatedAt; self.packs = packs
    }

    public func validate() throws {
        guard schemaVersion == 1, (0...LibraryValidation.maximumVersion).contains(version),
              LibraryValidation.validTimestamp(updatedAt), packs.count <= 100,
              Set(packs.map(\.id)).count == packs.count,
              version != 0 || (packs.isEmpty && updatedAt == 0),
              packs.allSatisfy({ $0.updatedAt <= updatedAt }) else { throw PublicLibraryError.invalidResponse }
        try packs.forEach { try $0.validate() }
        try LibraryValidation.size(self, maximum: LibraryValidation.manifestBytes)
    }

    private enum CodingKeys: String, CodingKey { case schemaVersion, version, updatedAt, packs }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(schemaVersion: try c.decode(Int.self, forKey: .schemaVersion),
                  version: try c.decode(Int.self, forKey: .version),
                  updatedAt: try c.decode(Double.self, forKey: .updatedAt),
                  packs: try c.decode([StudyPackSummary].self, forKey: .packs))
        try validate()
    }
}

public struct StudyPackSummary: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let version: Int
    public let courseID: String
    public let title: String
    public let summary: String
    public let cardCount: Int
    public let questionCount: Int
    public let updatedAt: Double
    public var cacheKey: String { "\(id):\(version)" }
    public var courseTitle: String {
        switch courseID {
        case "ap-biology": return "AP Biology"
        case "ap-calculus-ab": return "AP Calculus AB"
        case "ap-us-history": return "AP U.S. History"
        default: return "AP practice"
        }
    }

    public init(id: String, version: Int, courseID: String, title: String, summary: String,
                cardCount: Int, questionCount: Int, updatedAt: Double) {
        self.id = id; self.version = version; self.courseID = courseID; self.title = title
        self.summary = summary; self.cardCount = cardCount; self.questionCount = questionCount; self.updatedAt = updatedAt
    }

    public func validate() throws {
        guard LibraryValidation.validID(id), (1...LibraryValidation.maximumVersion).contains(version),
              LibraryValidation.courses.contains(courseID), (0...50).contains(cardCount),
              (0...20).contains(questionCount), LibraryValidation.validTimestamp(updatedAt) else {
            throw PublicLibraryError.invalidResponse
        }
        try LibraryValidation.text(title, maximum: 120)
        try LibraryValidation.text(summary, maximum: 500)
    }

    private enum CodingKeys: String, CodingKey { case id, version, courseID, title, summary, cardCount, questionCount, updatedAt }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id), version: try c.decode(Int.self, forKey: .version),
                  courseID: try c.decode(String.self, forKey: .courseID), title: try c.decode(String.self, forKey: .title),
                  summary: try c.decode(String.self, forKey: .summary), cardCount: try c.decode(Int.self, forKey: .cardCount),
                  questionCount: try c.decode(Int.self, forKey: .questionCount), updatedAt: try c.decode(Double.self, forKey: .updatedAt))
        try validate()
    }
}

public struct StudyPack: Codable, Equatable, Identifiable, Sendable {
    public let schemaVersion: Int
    public let id: String
    public let version: Int
    public let courseID: String
    public let summary: String
    public let updatedAt: Double
    public let content: StudyPackContent
    public var catalogSummary: StudyPackSummary {
        StudyPackSummary(id: id, version: version, courseID: courseID, title: content.title, summary: summary,
                         cardCount: content.cards.count, questionCount: content.questions.count, updatedAt: updatedAt)
    }

    public init(schemaVersion: Int = 1, id: String, version: Int, courseID: String, summary: String,
                updatedAt: Double, content: StudyPackContent) {
        self.schemaVersion = schemaVersion; self.id = id; self.version = version; self.courseID = courseID
        self.summary = summary; self.updatedAt = updatedAt; self.content = content
    }

    public func validate(matching expected: StudyPackSummary? = nil) throws {
        guard schemaVersion == 1 else { throw PublicLibraryError.invalidResponse }
        try catalogSummary.validate()
        try content.validate()
        try LibraryValidation.size(self, maximum: LibraryValidation.packBytes)
        guard expected == nil || expected == catalogSummary else { throw PublicLibraryError.notCurrent }
    }

    private enum CodingKeys: String, CodingKey { case schemaVersion, id, version, courseID, summary, updatedAt, content, withdrawn }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard try c.decodeIfPresent(Bool.self, forKey: .withdrawn) != true else { throw PublicLibraryError.notCurrent }
        self.init(schemaVersion: try c.decode(Int.self, forKey: .schemaVersion), id: try c.decode(String.self, forKey: .id),
                  version: try c.decode(Int.self, forKey: .version), courseID: try c.decode(String.self, forKey: .courseID),
                  summary: try c.decode(String.self, forKey: .summary), updatedAt: try c.decode(Double.self, forKey: .updatedAt),
                  content: try c.decode(StudyPackContent.self, forKey: .content))
        try validate()
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion); try c.encode(id, forKey: .id)
        try c.encode(version, forKey: .version); try c.encode(courseID, forKey: .courseID)
        try c.encode(summary, forKey: .summary); try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(content, forKey: .content)
    }
}

public struct StudyPackContent: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let title: String
    public let notes: String
    public let cards: [StudyCard]
    public let questions: [StudyQuestion]

    public init(schemaVersion: Int = 1, title: String, notes: String = "", cards: [StudyCard] = [], questions: [StudyQuestion] = []) {
        self.schemaVersion = schemaVersion; self.title = title; self.notes = notes; self.cards = cards; self.questions = questions
    }
    public func validate() throws {
        guard schemaVersion == 1, cards.count <= 50, questions.count <= 20,
              !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !cards.isEmpty || !questions.isEmpty else {
            throw PublicLibraryError.invalidResponse
        }
        try LibraryValidation.text(title, maximum: 120)
        try LibraryValidation.text(notes, maximum: 12_000, optional: true)
        let ids = cards.map(\.id) + questions.map(\.id)
        guard Set(ids.map { $0.lowercased() }).count == ids.count else { throw PublicLibraryError.invalidResponse }
        try cards.forEach { try $0.validate() }; try questions.forEach { try $0.validate() }
        try LibraryValidation.size(self, maximum: LibraryValidation.contentBytes)
    }
    private enum CodingKeys: String, CodingKey { case schemaVersion, title, notes, cards, questions }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(schemaVersion: try c.decode(Int.self, forKey: .schemaVersion), title: try c.decode(String.self, forKey: .title),
                  notes: try c.decode(String.self, forKey: .notes), cards: try c.decode([StudyCard].self, forKey: .cards),
                  questions: try c.decode([StudyQuestion].self, forKey: .questions))
        try validate()
    }
}

public struct StudyCard: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let question: String
    public let answer: String
    public init(id: String, question: String, answer: String) { self.id = id; self.question = question; self.answer = answer }
    public func validate() throws {
        guard UUID(uuidString: id) != nil else { throw PublicLibraryError.invalidResponse }
        try LibraryValidation.text(question, maximum: 700); try LibraryValidation.text(answer, maximum: 1_500)
    }
    private enum CodingKeys: String, CodingKey { case id, question, answer }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id), question: try c.decode(String.self, forKey: .question), answer: try c.decode(String.self, forKey: .answer))
        try validate()
    }
}

public struct StudyQuestion: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let prompt: String
    public let options: [String]
    public let correctOptionIndex: Int
    public let explanation: String
    public init(id: String, prompt: String, options: [String], correctOptionIndex: Int, explanation: String) {
        self.id = id; self.prompt = prompt; self.options = options; self.correctOptionIndex = correctOptionIndex; self.explanation = explanation
    }
    public func validate() throws {
        guard UUID(uuidString: id) != nil, options.count == 4, (0..<4).contains(correctOptionIndex),
              Set(options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }).count == 4 else {
            throw PublicLibraryError.invalidResponse
        }
        try LibraryValidation.text(prompt, maximum: 700); try LibraryValidation.text(explanation, maximum: 1_500)
        try options.forEach { try LibraryValidation.text($0, maximum: 350) }
    }
    private enum CodingKeys: String, CodingKey { case id, prompt, options, correctOptionIndex, explanation }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id), prompt: try c.decode(String.self, forKey: .prompt),
                  options: try c.decode([String].self, forKey: .options), correctOptionIndex: try c.decode(Int.self, forKey: .correctOptionIndex),
                  explanation: try c.decode(String.self, forKey: .explanation))
        try validate()
    }
}

public enum PublicLibraryError: Error, LocalizedError, Equatable, Sendable {
    case invalidResponse, invalidCache, notCurrent, connectivity, unavailable, accessDenied, serverRejected, cacheUnavailable, invalidConfiguration
    public var isConnectivityFailure: Bool { self == .connectivity || self == .unavailable }
    public var errorDescription: String? {
        switch self {
        case .invalidResponse: return "The public library response couldn't be read. Refresh and try again."
        case .invalidCache: return "The saved public library couldn't be read. Connect and refresh it."
        case .notCurrent: return "This pack changed or is no longer published. Refresh the collection and reopen it."
        case .connectivity, .unavailable: return "Couldn't connect to the public library. Check your connection and try again."
        case .accessDenied: return "The public library couldn't authorize this request. Please try again later."
        case .serverRejected: return "This public pack isn't available right now. Refresh and try again."
        case .cacheUnavailable: return "The collection couldn't be saved on this device. Offline copies may be unavailable."
        case .invalidConfiguration: return "The public library address isn't configured correctly."
        }
    }
}

enum LibraryValidation {
    static let manifestBytes = 300_000
    static let packBytes = 90_000
    static let contentBytes = 80_000
    static let cacheBytes = manifestBytes + 20 * packBytes + 1_000
    static let maximumVersion = 1_000_000_000
    static let courses = ["ap-biology", "ap-calculus-ab", "ap-us-history"]
    static func validID(_ value: String) -> Bool {
        guard (1...80).contains(value.utf8.count),
              let range = value.range(of: "^[a-z0-9]+(?:-[a-z0-9]+)*$", options: .regularExpression) else { return false }
        return range == value.startIndex..<value.endIndex
    }
    static func validTimestamp(_ value: Double) -> Bool {
        value.isFinite && value >= 0 && value <= 9_007_199_254_740_991 && value.rounded() == value
    }
    static func text(_ value: String, maximum: Int, optional: Bool = false) throws {
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (optional || !clean.isEmpty), clean.unicodeScalars.count <= maximum, clean.utf8.count <= maximum * 4,
              !clean.unicodeScalars.contains(where: { ($0.value < 32 && ![9, 10, 13].contains($0.value)) || $0.value == 127 }),
              clean.range(of: "</?[A-Za-z!][^>]*>", options: .regularExpression) == nil else { throw PublicLibraryError.invalidResponse }
    }
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.withoutEscapingSlashes]
        return try encoder.encode(value)
    }
    static func size<T: Encodable>(_ value: T, maximum: Int) throws {
        guard try encode(value).count <= maximum else { throw PublicLibraryError.invalidResponse }
    }
    /// Checks raw dictionaries before Codable discards unknown fields.
    static func rawData(_ value: Any, maximum: Int) throws -> Data {
        guard JSONSerialization.isValidJSONObject(value) else { throw PublicLibraryError.invalidResponse }
        let data = try JSONSerialization.data(withJSONObject: value, options: [.withoutEscapingSlashes])
        guard data.count <= maximum else { throw PublicLibraryError.invalidResponse }
        return data
    }
    static func rawPack(_ value: Any) throws -> Data {
        let data = try rawData(value, maximum: packBytes)
        guard let dictionary = value as? [String: Any], let content = dictionary["content"] else { throw PublicLibraryError.invalidResponse }
        _ = try rawData(content, maximum: contentBytes)
        return data
    }
}
