import Foundation

public struct PublicLibrarySnapshot: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let manifest: StudyManifest
    /// Oldest opened first; the app controls the twenty-entry recency policy.
    public let packs: [StudyPack]

    public init(schemaVersion: Int = 1, manifest: StudyManifest, packs: [StudyPack]) {
        self.schemaVersion = schemaVersion; self.manifest = manifest; self.packs = packs
    }

    public func validate() throws {
        do {
            guard schemaVersion == 1, packs.count <= 20, Set(packs.map(\.id)).count == packs.count else {
                throw PublicLibraryError.invalidCache
            }
            try manifest.validate()
            for pack in packs {
                guard let summary = manifest.packs.first(where: { $0.id == pack.id }) else { throw PublicLibraryError.invalidCache }
                try pack.validate(matching: summary)
            }
            try LibraryValidation.size(self, maximum: LibraryValidation.cacheBytes)
        } catch { throw PublicLibraryError.invalidCache }
    }

    private enum CodingKeys: String, CodingKey { case schemaVersion, manifest, packs }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(schemaVersion: try c.decode(Int.self, forKey: .schemaVersion),
                  manifest: try c.decode(StudyManifest.self, forKey: .manifest), packs: try c.decode([StudyPack].self, forKey: .packs))
        try validate()
    }
}

/// Stores public editorial content only, in the companion's own app sandbox.
public struct PublicLibraryCache: Sendable {
    public let fileURL: URL

    public init(directory: URL? = nil) {
        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("StudySpatialPublicLibrary", isDirectory: true)
        fileURL = base.appendingPathComponent("catalog-v1.json")
    }

    public func load() throws -> PublicLibrarySnapshot? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        let data: Data
        do {
            let size = try fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max
            guard size <= LibraryValidation.cacheBytes else { throw PublicLibraryError.invalidCache }
            data = try Data(contentsOf: fileURL)
        } catch let error as PublicLibraryError { throw error }
        catch { throw PublicLibraryError.cacheUnavailable }
        do {
            guard data.count <= LibraryValidation.cacheBytes,
                  let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let manifest = raw["manifest"], let packs = raw["packs"] as? [Any] else { throw PublicLibraryError.invalidCache }
            _ = try LibraryValidation.rawData(manifest, maximum: LibraryValidation.manifestBytes)
            for pack in packs { _ = try LibraryValidation.rawPack(pack) }
            return try JSONDecoder().decode(PublicLibrarySnapshot.self, from: data)
        } catch { throw PublicLibraryError.invalidCache }
    }

    public func save(_ snapshot: PublicLibrarySnapshot) throws {
        try snapshot.validate()
        do {
            let data = try LibraryValidation.encode(snapshot)
            var directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var values = URLResourceValues(); values.isExcludedFromBackup = true
            try directory.setResourceValues(values)
            try data.write(to: fileURL, options: [.atomic])
        } catch { throw PublicLibraryError.cacheUnavailable }
    }

    public func clear() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do { try FileManager.default.removeItem(at: fileURL) }
        catch { throw PublicLibraryError.cacheUnavailable }
    }
}
