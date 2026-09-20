import Foundation
import CryptoKit

struct StudySourceText: Identifiable, Codable, Equatable {
    var id = UUID()
    let displayName: String
    let text: String
    var pageNumber: Int? = nil
}

struct StudySourceReference: Codable, Equatable, Identifiable {
    let id: String
    // Used only while verifying the model's response. Original excerpts are not
    // serialized into generated history documents.
    var quote: String? = nil
    enum CodingKeys: String, CodingKey { case id, quote }
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
    }
}

struct SourceEvidenceLocation: Identifiable, Codable, Equatable {
    enum Kind: String, Codable { case paragraph, image }
    let id: String
    let label: String
    let kind: Kind
}

struct SourceEvidenceItem: Codable, Equatable, Identifiable {
    var id: String { location.id }
    let location: SourceEvidenceLocation
    var text: String? = nil
    var image: StudySourceImage? = nil
}

struct SourceEvidenceArchive: Codable, Equatable {
    let studySetID: UUID
    let items: [SourceEvidenceItem]
    var ownerID: String? = nil

    static func items(for draft: StudySourceDraft) throws -> [SourceEvidenceItem] {
        guard draft.documents.count <= 12 else { throw SourceStudyError.sourceTooLong }
        var items: [SourceEvidenceItem] = []
        let sources = [StudySourceText(displayName: "Pasted notes", text: draft.text)] + draft.documents
        for (sourceIndex, source) in sources.enumerated() {
            if let page = source.pageNumber, !(1...500).contains(page) { throw SourceStudyError.invalidResponse }
            let normalized = source.text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            let paragraphs = normalized.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            for (paragraphIndex, text) in paragraphs.enumerated() {
                let base = sourceIndex == 0 ? "Pasted notes" : "Document \(sourceIndex)"
                let page = source.pageNumber.map { ", page \($0)" } ?? ""
                let label = "\(base)\(page), paragraph \(paragraphIndex + 1)"
                let location = SourceEvidenceLocation(id: "text-\(sourceIndex)-p-\(paragraphIndex + 1)", label: label, kind: .paragraph)
                items.append(SourceEvidenceItem(location: location, text: text))
            }
        }
        for (index, image) in draft.images.enumerated() {
            if let page = image.pageNumber, !(1...500).contains(page) { throw SourceStudyError.invalidResponse }
            let page = image.pageNumber.map { ", page \($0)" } ?? ""
            items.append(SourceEvidenceItem(location: SourceEvidenceLocation(id: "image-\(index + 1)", label: "Source picture \(index + 1)\(page)", kind: .image), image: image))
        }
        guard items.count <= 150 else { throw SourceStudyError.sourceTooLong }
        return items
    }

    static func validate(_ references: [StudySourceReference], against items: [SourceEvidenceItem]) throws -> [StudySourceReference] {
        guard (1...4).contains(references.count), Set(references.map(\.id)).count == references.count else { throw SourceStudyError.invalidResponse }
        return try references.map { reference in
            guard let item = items.first(where: { $0.id == reference.id }) else { throw SourceStudyError.invalidResponse }
            if item.location.kind == .paragraph {
                guard let quote = reference.quote, (8...500).contains(quote.count),
                      let text = item.text, normalize(text).contains(normalize(quote)) else { throw SourceStudyError.invalidResponse }
            } else if let quote = reference.quote, !quote.isEmpty {
                // We cannot verify a transcribed image quotation without OCR.
                throw SourceStudyError.invalidResponse
            }
            return StudySourceReference(id: reference.id)
        }
    }

    private static func normalize(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }
}

/// Opt-in local originals; never passed to Firebase or placed in a shared pack.
/// Account hashes prevent path injection and keep another account's sources apart.
final class SourceEvidenceVault {
    static let shared = SourceEvidenceVault()
    private let directory: URL
    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("StudySourceEvidence", isDirectory: true)
    }

    func save(_ archive: SourceEvidenceArchive, userID: String) throws {
        guard !userID.isEmpty, archive.ownerID == userID else { throw SourceStudyError.accountChanged }
        let url = path(archive.studySetID, userID: userID)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var excluded = URLResourceValues()
        excluded.isExcludedFromBackup = true
        var directoryURL = url.deletingLastPathComponent()
        try directoryURL.setResourceValues(excluded)
        let data = try JSONEncoder().encode(archive)
        guard data.count <= 5_000_000 else { throw SourceStudyError.sourceTooLong }
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        var mutableURL = url
        try mutableURL.setResourceValues(excluded)
    }

    func load(_ id: UUID, userID: String) -> SourceEvidenceArchive? {
        guard !userID.isEmpty else { return nil }
        let url = path(id, userID: userID)
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 5_000_000,
              let data = try? Data(contentsOf: url), data.count <= 5_000_000,
              let result = try? JSONDecoder().decode(SourceEvidenceArchive.self, from: data), result.studySetID == id, result.ownerID == userID else { return nil }
        return result
    }

    func remove(_ id: UUID, userID: String) throws {
        let url = path(id, userID: userID)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    func erase(userID: String) throws {
        let folder = path(UUID(), userID: userID).deletingLastPathComponent()
        if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
    }

    private func path(_ id: UUID, userID: String) -> URL {
        let hash = SHA256.hash(data: Data(userID.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(hash, isDirectory: true).appendingPathComponent(id.uuidString).appendingPathExtension("json")
    }
}
