import XCTest
import FirebaseFunctions
@testable import StudyAI

@MainActor final class PublicStudyLibraryTests: XCTestCase {
    func testGuestReadsUseOnlyPublicCallablePayloadAndCacheAfterSuccessfulOpen() async throws {
        let pack = fixture()
        let client = PublicLibraryTestClient([.success(try raw(manifest([pack]))), .success(try response(pack))])
        let cache = PublicLibraryTestCache()
        let store = PublicStudyLibraryStore(client: client, cache: cache)
        await store.refresh()
        XCTAssertEqual(store.summaries, [pack.catalogSummary])
        XCTAssertFalse(store.isAvailableOffline(pack.catalogSummary))
        await store.open(pack.catalogSummary)
        XCTAssertEqual(store.pack, pack)
        XCTAssertTrue(store.isAvailableOffline(pack.catalogSummary))
        XCTAssertEqual(client.requests[0].name, "publicStudyLibraryList")
        XCTAssertTrue(client.requests[0].data.isEmpty)
        XCTAssertEqual(Set(client.requests[1].data.keys), ["packID", "version"])
        XCTAssertEqual(client.requests[1].data["version"] as? Int, 1)
        let restored = PublicStudyLibraryStore(client: PublicLibraryTestClient([]), cache: cache)
        XCTAssertEqual(restored.summaries, store.summaries)
        XCTAssertTrue(restored.isAvailableOffline(pack.catalogSummary))
        XCTAssertTrue(restored.isUsingCachedManifest)
    }

    func testMalformedManifestsPreserveLastValidList() async throws {
        let pack = fixture()
        var invalid: [[String: Any]] = []
        let valid = try raw(manifest([pack]))
        var changed = valid; changed["schemaVersion"] = 2; invalid.append(changed)
        changed = valid; changed["version"] = -1; invalid.append(changed)
        changed = valid; changed["version"] = 0; invalid.append(changed)
        changed = valid; changed["updatedAt"] = 0.5; invalid.append(changed)
        changed = valid; changed["updatedAt"] = 1; invalid.append(changed)
        changed = valid; changed["packs"] = [try raw(pack.catalogSummary), try raw(pack.catalogSummary)]; invalid.append(changed)
        for replacement: [String: Any] in [
            ["courseID": "ap-unknown"], ["id": "../secret"], ["id": "Upper-case"], ["id": "pack\n"],
            ["id": String(repeating: "a", count: 81)], ["version": 0], ["version": 1_000_000_001],
            ["title": "<script>bad</script>"], ["summary": String(repeating: "🧬", count: 501)],
            ["cardCount": 51], ["questionCount": 21], ["updatedAt": 9_007_199_254_740_992.0]
        ] {
            var summary = try raw(pack.catalogSummary)
            summary.merge(replacement) { _, new in new }
            changed = valid; changed["packs"] = [summary]; invalid.append(changed)
        }
        changed = valid; changed["padding"] = String(repeating: "x", count: 300_000); invalid.append(changed)
        let tooMany = (0..<101).map { fixture(id: "pack-\($0)") }
        invalid.append(try raw(manifest(tooMany)))
        let client = PublicLibraryTestClient([.success(valid)] + invalid.map { .success($0) })
        let store = PublicStudyLibraryStore(client: client, cache: PublicLibraryTestCache())
        await store.refresh()
        for _ in invalid {
            await store.refresh()
            XCTAssertEqual(store.summaries, [pack.catalogSummary])
            XCTAssertNotNil(store.errorMessage)
        }
    }

    func testUnicodeScalarBoundsAccept500ScalarsAndRejectCombiningOverflow() throws {
        let pack = fixture(summary: String(repeating: "🧬", count: 500))
        XCTAssertNoThrow(try pack.validate())
        let combining = String(repeating: "e\u{301}", count: 251)
        XCTAssertLessThan(combining.count, 500)
        XCTAssertThrowsError(try fixture(summary: combining).validate())
    }

    func testSlashRichBackendValidPackUsesUnescapedByteBudgetAndCaches() async throws {
        let original = fixture()
        var content = original.content
        content.notes = String(repeating: "/", count: 12_000)
        content.questions = []
        content.cards = (0..<29).map { index in
            SharedPackCard(id: String(format: "11111111-1111-4111-8111-%012d", index),
                           question: String(repeating: "/", count: 700), answer: String(repeating: "/", count: 1_500))
        }
        let pack = PublicStudyPack(schemaVersion: 1, id: original.id, version: 1, courseID: original.courseID,
                                   summary: original.summary, updatedAt: original.updatedAt, content: content)
        XCTAssertLessThan(try PublicStudyValidation.encode(content).count, 80_000)
        XCTAssertGreaterThan(try JSONEncoder().encode(pack).count, 90_000, "Default slash escaping inflates this otherwise valid fixture")
        let cache = PublicLibraryTestCache()
        let store = PublicStudyLibraryStore(client: PublicLibraryTestClient([.success(try raw(manifest([pack]))), .success(try response(pack))]), cache: cache)
        await store.refresh()
        await store.open(pack.catalogSummary)
        XCTAssertEqual(store.pack, pack)
        XCTAssertNil(store.errorMessage)
        XCTAssertTrue(store.isAvailableOffline(pack.catalogSummary))
        XCTAssertLessThan(try XCTUnwrap(cache.data).count, 90_000)
        XCTAssertTrue(PublicStudyLibraryStore(client: PublicLibraryTestClient([]), cache: cache).isAvailableOffline(pack.catalogSummary))
    }

    func testMalformedPacksNeverUseSavedFallbackAndRemoveCachedVersion() async throws {
        let pack = fixture()
        let valid = try raw(pack)
        var invalid: [[String: Any]] = []
        for replacement: [String: Any] in [
            ["schemaVersion": 2], ["id": "another-pack"], ["version": 2],
            ["courseID": "ap-us-history"], ["summary": "Changed without a version"], ["updatedAt": -1]
        ] {
            var row = valid; row.merge(replacement) { _, new in new }; invalid.append(["pack": row])
        }
        var content = pack.content; content.questions[0].options = ["A", "A", "C", "D"]
        var row = valid; row["content"] = try raw(content); invalid.append(["pack": row])
        row = valid; row["padding"] = String(repeating: "x", count: 90_000); invalid.append(["pack": row])
        for response in invalid {
            let cache = try seededCache(pack)
            let store = PublicStudyLibraryStore(client: PublicLibraryTestClient([.success(response)]), cache: cache)
            await store.open(pack.catalogSummary)
            XCTAssertNil(store.pack)
            XCTAssertFalse(store.isAvailableOffline(pack.catalogSummary))
            XCTAssertNotNil(store.errorMessage)
            let restored = PublicStudyLibraryStore(client: PublicLibraryTestClient([]), cache: cache)
            XCTAssertFalse(restored.isAvailableOffline(pack.catalogSummary))
        }
    }

    func testOnlyNetworkAndUnavailableErrorsUseSavedPack() async throws {
        let pack = fixture()
        let permitted = [NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet),
                         NSError(domain: FunctionsErrorDomain, code: FunctionsErrorCode.unavailable.rawValue),
                         NSError(domain: FunctionsErrorDomain, code: FunctionsErrorCode.deadlineExceeded.rawValue)]
        for error in permitted {
            let store = PublicStudyLibraryStore(client: PublicLibraryTestClient([.failure(error)]), cache: try seededCache(pack))
            await store.open(pack.catalogSummary)
            XCTAssertEqual(store.pack, pack)
            XCTAssertTrue(store.isUsingCachedPack)
            XCTAssertTrue(store.errorMessage?.contains("saved offline copy") == true)
        }
        let denied = [FunctionsErrorCode.permissionDenied, .notFound, .failedPrecondition, .unauthenticated, .invalidArgument, .internal, .resourceExhausted, .unimplemented]
        for code in denied {
            let cache = try seededCache(pack)
            let client = PublicLibraryTestClient([.failure(NSError(domain: FunctionsErrorDomain, code: code.rawValue)), .failure(permitted[0])])
            let store = PublicStudyLibraryStore(client: client, cache: cache)
            await store.open(pack.catalogSummary)
            XCTAssertNil(store.pack)
            XCTAssertFalse(store.isAvailableOffline(pack.catalogSummary))
            await store.open(pack.catalogSummary)
            XCTAssertNil(store.pack, "A later offline request must not revive the invalidated pack")
        }
        XCTAssertFalse(PublicStudyLibraryError.allowsOfflineFallback(NSError(domain: NSURLErrorDomain, code: NSURLErrorServerCertificateUntrusted)))
        XCTAssertFalse(PublicStudyLibraryError.allowsOfflineFallback(CancellationError()))
    }

    func testRefreshFailureKeepsCachedCatalogButNoInventedPack() async throws {
        let pack = fixture()
        let cache = PublicLibraryTestCache(data: try JSONEncoder().encode(PublicStudyLibrarySnapshot(schemaVersion: 1, manifest: manifest([pack]), packs: [])))
        let client = PublicLibraryTestClient([.failure(offline), .failure(offline)])
        let store = PublicStudyLibraryStore(client: client, cache: cache)
        await store.refresh()
        XCTAssertEqual(store.summaries, [pack.catalogSummary])
        XCTAssertTrue(store.isUsingCachedManifest)
        await store.open(pack.catalogSummary)
        XCTAssertNil(store.pack)
        XCTAssertNotNil(store.errorMessage)
    }

    func testValidEmptyCatalogWithdrawsEverythingAndPersistsAcrossRestart() async throws {
        let pack = fixture()
        let cache = try seededCache(pack)
        let client = PublicLibraryTestClient([.success(try raw(manifest([], version: 0)))])
        let store = PublicStudyLibraryStore(client: client, cache: cache)
        await store.refresh()
        XCTAssertTrue(store.summaries.isEmpty)
        XCTAssertFalse(store.isAvailableOffline(pack.catalogSummary))
        XCTAssertFalse(store.isUsingCachedManifest)
        await store.open(pack.catalogSummary)
        XCTAssertNil(store.pack)
        XCTAssertEqual(client.requests.count, 1, "Withdrawn summaries cannot trigger a get")
        let restored = PublicStudyLibraryStore(client: PublicLibraryTestClient([]), cache: cache)
        XCTAssertTrue(restored.summaries.isEmpty)
        XCTAssertFalse(restored.isAvailableOffline(pack.catalogSummary))
    }

    func testNewPublishedVersionInvalidatesPriorProgressContentAndOfflinePack() async throws {
        let previous = fixture()
        let current = fixture(version: 2)
        let store = PublicStudyLibraryStore(client: PublicLibraryTestClient([.success(try raw(manifest([current], version: 2))), .failure(offline)]), cache: try seededCache(previous))
        await store.refresh()
        XCTAssertEqual(store.summaries, [current.catalogSummary])
        XCTAssertFalse(store.isAvailableOffline(previous.catalogSummary))
        XCTAssertFalse(store.isAvailableOffline(current.catalogSummary))
        await store.open(current.catalogSummary)
        XCTAssertNil(store.pack)
    }

    func testVersionedQuestionAndCardIDsIsolateCorrectionsAndOtherPacks() throws {
        let pack = fixture()
        let revised = fixture(version: 2)
        let other = fixture(id: "another-pack")
        XCTAssertNotEqual(pack.practiceTest.id, revised.practiceTest.id)
        XCTAssertNotEqual(pack.practiceTest.questions[0].id, revised.practiceTest.questions[0].id)
        XCTAssertNotEqual(pack.practiceTest.questions[0].id, other.practiceTest.questions[0].id)
        XCTAssertNotEqual(pack.practiceCards[0].id, revised.practiceCards[0].id)
        XCTAssertNotEqual(pack.practiceCards[0].id, other.practiceCards[0].id)
        XCTAssertEqual(pack.practiceTest, fixture().practiceTest)
        var session = APTestSession(test: pack.practiceTest)
        session.select(optionIndex: 0, forQuestionID: pack.practiceTest.questions[0].id)
        XCTAssertTrue(session.submit())
        XCTAssertEqual(session.score, 1)
        XCTAssertTrue(SavedStudyRound(test: pack.practiceTest, session: session, attemptID: UUID(), updatedAt: Date()).isValid)
        XCTAssertTrue(pack.chatContext.body.contains(pack.content.notes))
        XCTAssertTrue(pack.chatContext.body.contains("Card 1"))
        XCTAssertTrue(pack.chatContext.body.contains("Question 1"))
    }

    func testCacheCorruptionUnknownSchemaOversizeAndTooManyPacksAreRejected() throws {
        let pack = fixture()
        let many = (0..<21).map { fixture(id: "pack-\($0)") }
        let invalid: [Data] = [Data("broken".utf8), Data(repeating: 32, count: PublicStudyValidation.cacheBytes + 1),
            try JSONEncoder().encode(PublicStudyLibrarySnapshot(schemaVersion: 2, manifest: manifest([pack]), packs: [pack])),
            try JSONEncoder().encode(PublicStudyLibrarySnapshot(schemaVersion: 1, manifest: manifest(many), packs: many)),
            try JSONEncoder().encode(PublicStudyLibrarySnapshot(schemaVersion: 1, manifest: manifest([]), packs: [pack]))]
        for data in invalid {
            let cache = PublicLibraryTestCache(data: data)
            let store = PublicStudyLibraryStore(client: PublicLibraryTestClient([]), cache: cache)
            XCTAssertTrue(store.summaries.isEmpty)
            XCTAssertNil(store.pack)
            XCTAssertNotNil(store.errorMessage)
            XCTAssertNil(cache.data)
        }
    }

    func testCacheKeepsOnlyTwentyMostRecentlyOpenedPacks() async throws {
        let packs = (0..<21).map { fixture(id: "pack-\($0)") }
        let client = PublicLibraryTestClient([.success(try raw(manifest(packs)))] + (try packs.map { .success(try response($0)) }))
        let cache = PublicLibraryTestCache()
        let store = PublicStudyLibraryStore(client: client, cache: cache)
        await store.refresh()
        for pack in packs { await store.open(pack.catalogSummary) }
        XCTAssertFalse(store.isAvailableOffline(packs[0].catalogSummary))
        XCTAssertTrue(store.isAvailableOffline(packs[20].catalogSummary))
        let saved = try JSONDecoder().decode(PublicStudyLibrarySnapshot.self, from: XCTUnwrap(cache.data))
        XCTAssertEqual(saved.packs.count, 20)
        XCTAssertEqual(saved.packs.first?.id, packs[1].id)
    }

    func testFailedDiskSaveDoesNotClaimOfflineAvailabilityAndInvalidationClearsOldSnapshot() async throws {
        let pack = fixture()
        let cache = try seededCache(pack); cache.failSaves = true
        let client = PublicLibraryTestClient([.success(try response(pack)), .success(try raw(manifest([], version: 2)))])
        let store = PublicStudyLibraryStore(client: client, cache: cache)
        await store.open(pack.catalogSummary)
        XCTAssertEqual(store.pack, pack, "Online content remains usable despite a disk failure")
        XCTAssertFalse(store.isAvailableOffline(pack.catalogSummary))
        XCTAssertTrue(store.errorMessage?.contains("couldn't be saved") == true)
        XCTAssertNil(cache.data)
        await store.refresh()
        XCTAssertNil(store.pack)
        XCTAssertTrue(store.summaries.isEmpty)
        XCTAssertNil(cache.data)
        XCTAssertTrue(PublicStudyLibraryStore(client: PublicLibraryTestClient([]), cache: cache).summaries.isEmpty)
    }

    func testCancellationDiscardsLateResponseButPreservesAlreadyOpenedPack() async throws {
        let pack = fixture()
        let start = expectation(description: "Public request started")
        let client = PublicLibraryHoldingClient { start.fulfill() }
        let store = PublicStudyLibraryStore(client: client, cache: try seededCache(pack))
        let task = Task { await store.refresh() }
        await fulfillment(of: [start], timeout: 2)
        store.cancelPending()
        client.complete(try raw(manifest([])))
        await task.value
        XCTAssertFalse(store.isLoading)
        XCTAssertEqual(store.summaries, [pack.catalogSummary])
        let opened = PublicStudyLibraryStore(client: PublicLibraryTestClient([.failure(offline)]), cache: try seededCache(pack))
        await opened.open(pack.catalogSummary)
        opened.cancelPending()
        XCTAssertEqual(opened.pack, pack)
        XCTAssertTrue(opened.isAvailableOffline(pack.catalogSummary))
    }

    func testAtomicFileCacheRoundTripAndBounds() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = PublicStudyLibraryFileCache(directory: directory)
        XCTAssertNil(try cache.load())
        let pack = fixture()
        let data = try JSONEncoder().encode(PublicStudyLibrarySnapshot(schemaVersion: 1, manifest: manifest([pack]), packs: [pack]))
        try cache.save(data)
        XCTAssertEqual(try cache.load(), data)
        XCTAssertThrowsError(try cache.save(Data(repeating: 0, count: PublicStudyValidation.cacheBytes + 1)))
        XCTAssertEqual(try cache.load(), data, "A rejected replacement leaves the valid file intact")
        try cache.clear()
        XCTAssertNil(try cache.load())
    }

    func testTwoStoresMergeOpenedPacksWithoutLosingEachOthersOfflineCopies() async throws {
        let first = fixture(id: "first-pack")
        let second = fixture(id: "second-pack")
        let cache = PublicLibraryTestCache(data: try JSONEncoder().encode(PublicStudyLibrarySnapshot(schemaVersion: 1, manifest: manifest([first, second]), packs: [])))
        let storeA = PublicStudyLibraryStore(client: PublicLibraryTestClient([.success(try response(first))]), cache: cache)
        let storeB = PublicStudyLibraryStore(client: PublicLibraryTestClient([.success(try response(second))]), cache: cache)
        await storeA.open(first.catalogSummary)
        await storeB.open(second.catalogSummary)
        let restored = PublicStudyLibraryStore(client: PublicLibraryTestClient([]), cache: cache)
        XCTAssertTrue(restored.isAvailableOffline(first.catalogSummary))
        XCTAssertTrue(restored.isAvailableOffline(second.catalogSummary))
    }

    func testLatePackResponseCannotReviveWithdrawalPublishedByAnotherStore() async throws {
        let pack = fixture()
        let cache = try seededCache(pack)
        let start = expectation(description: "Older pack read started")
        let oldClient = PublicLibraryHoldingClient { start.fulfill() }
        let oldStore = PublicStudyLibraryStore(client: oldClient, cache: cache)
        let task = Task { await oldStore.open(pack.catalogSummary) }
        await fulfillment(of: [start], timeout: 2)
        let newStore = PublicStudyLibraryStore(client: PublicLibraryTestClient([.success(try raw(manifest([], version: 2)))]), cache: cache)
        await newStore.refresh()
        oldClient.complete(try response(pack))
        await task.value
        XCTAssertNil(oldStore.pack)
        XCTAssertTrue(oldStore.summaries.isEmpty)
        XCTAssertFalse(oldStore.isAvailableOffline(pack.catalogSummary))
        let restored = PublicStudyLibraryStore(client: PublicLibraryTestClient([]), cache: cache)
        XCTAssertEqual(restored.manifest?.version, 2)
        XCTAssertTrue(restored.summaries.isEmpty)
    }

    func testOpeningUnchangedPackFromOlderStorePreservesNewCatalogMembership() async throws {
        let retained = fixture(id: "retained-pack")
        let withdrawn = fixture(id: "withdrawn-pack")
        let cache = PublicLibraryTestCache(data: try JSONEncoder().encode(PublicStudyLibrarySnapshot(schemaVersion: 1,
            manifest: manifest([retained, withdrawn]), packs: [retained, withdrawn])))
        let oldStore = PublicStudyLibraryStore(client: PublicLibraryTestClient([.success(try response(retained))]), cache: cache)
        let newStore = PublicStudyLibraryStore(client: PublicLibraryTestClient([.success(try raw(manifest([retained], version: 2)))]), cache: cache)
        await newStore.refresh()
        await oldStore.open(retained.catalogSummary)
        XCTAssertEqual(oldStore.pack, retained)
        let restored = PublicStudyLibraryStore(client: PublicLibraryTestClient([]), cache: cache)
        XCTAssertEqual(restored.manifest?.version, 2)
        XCTAssertEqual(restored.summaries, [retained.catalogSummary])
        XCTAssertTrue(restored.isAvailableOffline(retained.catalogSummary))
        XCTAssertFalse(restored.isAvailableOffline(withdrawn.catalogSummary))
    }

    func testLateCatalogResponseCannotOverwriteNewerCatalogOrExplicitReset() async throws {
        let pack = fixture()
        for withdrawalVersion in [0, 2] {
            let cache = try seededCache(pack)
            let start = expectation(description: "Older catalog read started \(withdrawalVersion)")
            let oldClient = PublicLibraryHoldingClient { start.fulfill() }
            let oldStore = PublicStudyLibraryStore(client: oldClient, cache: cache)
            let task = Task { await oldStore.refresh() }
            await fulfillment(of: [start], timeout: 2)
            let newer = PublicStudyLibraryStore(client: PublicLibraryTestClient([.success(try raw(manifest([], version: withdrawalVersion)))]), cache: cache)
            await newer.refresh()
            oldClient.complete(try raw(manifest([pack])))
            await task.value
            XCTAssertTrue(oldStore.summaries.isEmpty)
            XCTAssertNotNil(oldStore.errorMessage)
            let restored = PublicStudyLibraryStore(client: PublicLibraryTestClient([]), cache: cache)
            XCTAssertEqual(restored.manifest?.version, withdrawalVersion)
            XCTAssertTrue(restored.summaries.isEmpty)
        }
    }

    func testPreviewUsesProductionValidationAndNoNetwork() async throws {
        let store = PublicStudyLibraryPreview.store()
        await store.refresh()
        let summary = try XCTUnwrap(store.summaries.first)
        XCTAssertEqual(summary.id, "ap-calculus-derivatives")
        await store.open(summary)
        XCTAssertEqual(store.pack?.practiceCards.count, 2)
        XCTAssertEqual(store.pack?.practiceTest.questions.count, 2)
        XCTAssertNil(store.errorMessage)
    }

    private var offline: NSError { NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet) }
    private func fixture(id: String = "biology-membranes", version: Int = 1, summary: String = "Practice membrane structure and transport.") -> PublicStudyPack {
        var content = SharedPackContent(); content.title = "Membrane practice"; content.notes = "Cell membranes regulate entry and exit."
        content.cards = [SharedPackCard(id: "11111111-1111-4111-8111-111111111111", question: "What regulates entry?", answer: "The cell membrane.")]
        content.questions = [SharedPackQuestion(id: "22222222-2222-4222-8222-222222222222", prompt: "Which structure regulates entry?", options: ["Cell membrane", "Nucleus", "Ribosome", "Cytoskeleton"], correctOptionIndex: 0, explanation: "The membrane forms a selectively permeable boundary.")]
        return PublicStudyPack(schemaVersion: 1, id: id, version: version, courseID: "ap-biology", summary: summary, updatedAt: 1_800_000_000_000, content: content)
    }
    private func manifest(_ packs: [PublicStudyPack], version: Int = 1) -> PublicStudyManifest {
        PublicStudyManifest(schemaVersion: 1, version: version, updatedAt: version == 0 ? 0 : 1_800_000_000_000, packs: packs.map(\.catalogSummary))
    }
    private func raw<T: Encodable>(_ value: T) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as! [String: Any]
    }
    private func response(_ pack: PublicStudyPack) throws -> [String: Any] { ["pack": try raw(pack)] }
    private func seededCache(_ pack: PublicStudyPack) throws -> PublicLibraryTestCache {
        PublicLibraryTestCache(data: try JSONEncoder().encode(PublicStudyLibrarySnapshot(schemaVersion: 1, manifest: manifest([pack]), packs: [pack])))
    }
}

private final class PublicLibraryTestCache: PublicStudyLibraryCaching {
    var data: Data?
    var failSaves = false
    init(data: Data? = nil) { self.data = data }
    func load() throws -> Data? { data }
    func save(_ data: Data) throws {
        if failSaves { throw CocoaError(.fileWriteOutOfSpace) }
        self.data = data
    }
    func clear() throws { data = nil }
}

@MainActor private final class PublicLibraryTestClient: SharedLibraryCalling {
    var requests: [(name: String, data: [String: Any])] = []
    var responses: [Result<Any, Error>]
    init(_ responses: [Result<Any, Error>]) { self.responses = responses }
    func call(_ name: String, data: [String: Any]) async throws -> Any {
        requests.append((name, data))
        guard !responses.isEmpty else { throw PublicStudyLibraryError.invalidResponse }
        return try responses.removeFirst().get()
    }
}

@MainActor private final class PublicLibraryHoldingClient: SharedLibraryCalling {
    let started: () -> Void
    var continuation: CheckedContinuation<Any, Error>?
    init(_ started: @escaping () -> Void) { self.started = started }
    func call(_ name: String, data: [String: Any]) async throws -> Any {
        try await withCheckedThrowingContinuation { continuation = $0; started() }
    }
    func complete(_ value: Any) { continuation?.resume(returning: value); continuation = nil }
}
