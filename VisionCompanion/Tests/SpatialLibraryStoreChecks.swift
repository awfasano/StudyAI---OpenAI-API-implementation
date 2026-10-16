import Foundation
import StudySpatialCore

/// Host-only async checks compile the actual app store, without UI or live requests.
@main
struct SpatialLibraryStoreChecks {
    @MainActor static func main() async throws {
        try await sameIDOldCompletionCannotClearNewOpen()
        try await refreshedEditionSurvivesOldFailure()
        try await cancelledOpenCannotFallbackOrEvict()
        try await offlineFallbackAndDeniedEviction()
        try await manifestMonotonicityAndWithdrawal()
        try await cancelledRefreshPreservesSnapshot()
        try await staleDetailIsRejected()
        try await recentCacheRemainsBounded()
        print("SpatialLibraryStore: 8 async reliability checks passed; no network requests.")
    }

    @MainActor private static func sameIDOldCompletionCannotClearNewOpen() async throws {
        let environment = try Environment(packs: [pack()])
        defer { environment.cleanup() }
        let old = Task { try await environment.store.open(pack().catalogSummary) }
        try await wait { environment.client.packRequests.count == 1 }
        let newer = Task { try await environment.store.open(pack().catalogSummary) }
        try await wait { environment.client.packRequests.count == 2 }
        environment.client.finishPack(0, .success(pack()))
        try await expectCancellation(old)
        try check(environment.store.openingID == pack().id, "Old same-ID defer must not clear the newer spinner")
        environment.client.finishPack(1, .success(pack()))
        _ = try await newer.value
        try check(environment.store.openingID == nil, "Current open must finish its spinner")
        try check(environment.store.openedPacks == [pack()], "Current open saves exactly once")
    }

    @MainActor private static func refreshedEditionSurvivesOldFailure() async throws {
        let original = pack(), revised = pack(version: 2)
        let environment = try Environment(packs: [original])
        defer { environment.cleanup() }
        let old = Task { try await environment.store.open(original.catalogSummary) }
        try await wait { environment.client.packRequests.count == 1 }
        let refresh = Task { await environment.store.refresh() }
        try await wait { environment.client.manifestRequests.count == 1 }
        try check(environment.store.openingID == nil, "Refresh invalidates the pending open immediately")
        environment.client.finishManifest(0, .success(manifest([revised], version: 2)))
        await refresh.value
        try check(environment.store.openedPacks.isEmpty, "A new edition evicts the old cached content")
        let current = Task { try await environment.store.open(revised.catalogSummary) }
        try await wait { environment.client.packRequests.count == 2 }
        environment.client.finishPack(1, .success(revised))
        _ = try await current.value
        environment.client.finishPack(0, .failure(PublicLibraryError.accessDenied))
        try await expectCancellation(old)
        try check(environment.store.openedPacks == [revised], "Old failed request cannot evict the new edition")
        try check(try environment.cache.load()?.packs == [revised], "New edition remains persisted")
    }

    @MainActor private static func cancelledOpenCannotFallbackOrEvict() async throws {
        for failure: PublicLibraryError in [.connectivity, .accessDenied] {
            let environment = try Environment(packs: [pack()])
            defer { environment.cleanup() }
            let operation = Task { try await environment.store.open(pack().catalogSummary) }
            try await wait { environment.client.packRequests.count == 1 }
            operation.cancel()
            environment.client.finishPack(0, .failure(failure))
            try await expectCancellation(operation)
            try check(environment.store.openedPacks == [pack()], "Cancelled request must not evict or replace saved content")
            try check(!environment.store.lastOpenWasOffline, "Cancelled request must not become a successful offline open")
            try check(environment.store.openingID == nil, "Cancelled current request releases its spinner")
        }
    }

    @MainActor private static func offlineFallbackAndDeniedEviction() async throws {
        let environment = try Environment(packs: [pack()])
        defer { environment.cleanup() }
        let refresh = Task { await environment.store.refresh() }
        try await wait { environment.client.manifestRequests.count == 1 }
        environment.client.finishManifest(0, .success(manifest([pack()])))
        await refresh.value
        try check(!environment.store.isOffline, "Successful refresh marks the catalog current")
        let offline = Task { try await environment.store.open(pack().catalogSummary) }
        try await wait { environment.client.packRequests.count == 1 }
        environment.client.finishPack(0, .failure(PublicLibraryError.connectivity))
        let saved = try await offline.value
        try check(saved == pack() && environment.store.lastOpenWasOffline, "Pack fallback must carry its own offline label")
        let denied = Task { try await environment.store.open(pack().catalogSummary) }
        try await wait { environment.client.packRequests.count == 2 }
        environment.client.finishPack(1, .failure(PublicLibraryError.accessDenied))
        do { _ = try await denied.value; throw Failure("Denied open unexpectedly succeeded") }
        catch let error as PublicLibraryError { try check(error == .accessDenied, "Preserve denial error") }
        try check(environment.store.openedPacks.isEmpty, "Denied content is removed from offline cache")
        try check(try environment.cache.load()?.packs.isEmpty == true, "Denied content eviction is persisted")
        let disconnected = Task { try await environment.store.open(pack().catalogSummary) }
        try await wait { environment.client.packRequests.count == 3 }
        environment.client.finishPack(2, .failure(PublicLibraryError.connectivity))
        do { _ = try await disconnected.value; throw Failure("Evicted content was revived offline") }
        catch let error as PublicLibraryError { try check(error == .connectivity, "No saved fallback after denial") }
    }

    @MainActor private static func manifestMonotonicityAndWithdrawal() async throws {
        let existing = manifest([pack()], version: 3)
        for incoming in [manifest([pack()], version: 2), manifest([pack(id: "changed")], version: 3)] {
            let environment = try Environment(packs: [pack()], catalog: existing)
            defer { environment.cleanup() }
            let operation = Task { await environment.store.refresh() }
            try await wait { environment.client.manifestRequests.count == 1 }
            environment.client.finishManifest(0, .success(incoming))
            await operation.value
            try check(environment.store.manifest == nil && environment.store.openedPacks.isEmpty, "Regressing/conflicting manifest fails closed")
            try check(try environment.cache.load() == nil, "Invalid manifest clears disk fallback")
        }
        let environment = try Environment(packs: [pack()], catalog: existing)
        defer { environment.cleanup() }
        let operation = Task { await environment.store.refresh() }
        try await wait { environment.client.manifestRequests.count == 1 }
        environment.client.finishManifest(0, .success(StudyManifest(version: 0, updatedAt: 0, packs: [])))
        await operation.value
        try check(environment.store.manifest?.version == 0 && environment.store.openedPacks.isEmpty, "Explicit valid zero reset withdraws all packs")
        do { _ = try await environment.store.open(pack().catalogSummary); throw Failure("Withdrawn pack opened") }
        catch let error as PublicLibraryError { try check(error == .notCurrent, "Withdrawn pack requires refresh") }
        try check(environment.client.packRequests.isEmpty, "Withdrawn summary cannot make a detail request")
    }

    @MainActor private static func cancelledRefreshPreservesSnapshot() async throws {
        let environment = try Environment(packs: [pack()])
        defer { environment.cleanup() }
        let operation = Task { await environment.store.refresh() }
        try await wait { environment.client.manifestRequests.count == 1 }
        operation.cancel()
        environment.client.finishManifest(0, .failure(PublicLibraryError.accessDenied))
        await operation.value
        try check(environment.store.manifest == manifest([pack()]) && environment.store.openedPacks == [pack()], "Cancelled refresh cannot clear saved content")
        try check(!environment.store.isRefreshing, "Cancelled refresh releases loading state")
    }

    @MainActor private static func staleDetailIsRejected() async throws {
        let environment = try Environment(packs: [pack()])
        defer { environment.cleanup() }
        let operation = Task { try await environment.store.open(pack().catalogSummary) }
        try await wait { environment.client.packRequests.count == 1 }
        environment.client.finishPack(0, .success(pack(version: 2)))
        do { _ = try await operation.value; throw Failure("Mismatched edition opened") }
        catch let error as PublicLibraryError { try check(error == .notCurrent, "Store verifies returned detail even with another transport") }
        try check(environment.store.openedPacks.isEmpty, "Malformed or stale detail cannot use offline fallback")
    }

    @MainActor private static func recentCacheRemainsBounded() async throws {
        let packs = (0..<21).map { pack(id: "pack-\($0)") }
        let environment = try Environment(packs: Array(packs.prefix(20)), catalog: manifest(packs))
        defer { environment.cleanup() }
        let operation = Task { try await environment.store.open(packs[20].catalogSummary) }
        try await wait { environment.client.packRequests.count == 1 }
        environment.client.finishPack(0, .success(packs[20]))
        _ = try await operation.value
        try check(environment.store.openedPacks == Array(packs.suffix(20)), "Cache retains exactly the twenty most recent packs")
        try check(try environment.cache.load()?.packs == Array(packs.suffix(20)), "Recency bound persists across app restart")
    }

    private static func pack(id: String = "test-pack", version: Int = 1) -> StudyPack {
        StudyPack(id: id, version: version, courseID: "ap-biology", summary: "Practice", updatedAt: 1_800_000_000_000,
                  content: StudyPackContent(title: "Public practice", notes: "Original notes."))
    }
    private static func manifest(_ packs: [StudyPack], version: Int = 1) -> StudyManifest {
        StudyManifest(version: version, updatedAt: 1_800_000_000_000, packs: packs.map(\.catalogSummary))
    }
    private static func check(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
        guard try condition() else { throw Failure(message) }
    }
    @MainActor private static func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<10_000 {
            if condition() { return }
            await Task.yield()
        }
        throw Failure("Expected async request was not started")
    }
    @MainActor private static func expectCancellation(_ task: Task<StudyPack, Error>) async throws {
        do { _ = try await task.value; throw Failure("Expected cancellation") }
        catch is CancellationError { }
    }

    @MainActor private struct Environment {
        let directory: URL
        let cache: PublicLibraryCache
        let client: ControlledLibraryClient
        let store: SpatialLibraryStore
        init(packs: [StudyPack], catalog: StudyManifest? = nil) throws {
            directory = FileManager.default.temporaryDirectory.appendingPathComponent("spatial-store-" + UUID().uuidString)
            cache = PublicLibraryCache(directory: directory)
            try cache.save(PublicLibrarySnapshot(manifest: catalog ?? SpatialLibraryStoreChecks.manifest(packs), packs: packs))
            client = ControlledLibraryClient()
            store = SpatialLibraryStore(client: client, cache: cache)
        }
        func cleanup() { try? FileManager.default.removeItem(at: directory) }
    }
    private struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }
}

@MainActor private final class ControlledLibraryClient: SpatialLibraryFetching {
    var manifestRequests: [CheckedContinuation<StudyManifest, Error>?] = []
    var packRequests: [CheckedContinuation<StudyPack, Error>?] = []
    func fetchManifest() async throws -> StudyManifest {
        try await withCheckedThrowingContinuation { manifestRequests.append($0) }
    }
    func fetchPack(summary: StudyPackSummary) async throws -> StudyPack {
        try await withCheckedThrowingContinuation { packRequests.append($0) }
    }
    func finishManifest(_ index: Int, _ result: Result<StudyManifest, Error>) {
        let continuation = manifestRequests[index]; manifestRequests[index] = nil
        continuation?.resume(with: result)
    }
    func finishPack(_ index: Int, _ result: Result<StudyPack, Error>) {
        let continuation = packRequests[index]; packRequests[index] = nil
        continuation?.resume(with: result)
    }
}
