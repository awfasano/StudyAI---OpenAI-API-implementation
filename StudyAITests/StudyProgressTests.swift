import XCTest
import UIKit
import WebKit
@testable import StudyAI

@MainActor final class StudyProgressTests: XCTestCase {
    private var directories: [URL] = []
    private func directory() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        directories.append(url)
        return url
    }
    override func tearDown() async throws {
        await MainActor.run {
            for url in directories { try? FileManager.default.removeItem(at: url) }
            directories = []
        }
        try await super.tearDown()
    }
    private var test: APPracticeTest { APPracticeTestCatalog.tests[0] }
    private func finished(_ test: APPracticeTest, correct: Bool, date: Date = Date(), id: UUID = UUID()) -> SavedStudyRound {
        var session = APTestSession(test: test)
        for question in test.questions {
            session.select(optionIndex: correct ? question.correctOptionIndex : (question.correctOptionIndex + 1) % 4, forQuestionID: question.id)
        }
        _ = session.submit()
        return SavedStudyRound(test: test, session: session, attemptID: id, updatedAt: date)
    }

    func testUnfinishedRoundSurvivesRelaunchIncludingPositionAndAnswers() throws {
        let path = directory()
        let store = StudyProgressStore(directory: path, userID: { nil }, observeAuth: false, sync: nil)
        var session = APTestSession(test: test)
        session.select(optionIndex: 2, forQuestionID: test.questions[0].id)
        session.go(to: 3)
        let round = SavedStudyRound(test: test, session: session, attemptID: UUID(), updatedAt: Date())
        XCTAssertTrue(store.saveRound(round))
        let restored = StudyProgressStore(directory: path, userID: { nil }, observeAuth: false, sync: nil)
        XCTAssertEqual(restored.savedRound(for: test), round)
        XCTAssertEqual(restored.savedRound(for: test)?.session.currentIndex, 3)
        var changed = test.questions
        changed.removeLast()
        XCTAssertNil(restored.savedRound(for: APPracticeTest(id: test.id, title: test.title, courseID: test.courseID, summary: test.summary, questions: changed)))
    }

    func testCompletedAttemptIsDeduplicatedAndLaterSuccessResolvesWeakSpots() {
        let store = StudyProgressStore(directory: directory(), userID: { nil }, observeAuth: false, sync: nil)
        let now = Date()
        let first = finished(test, correct: false, date: now)
        XCTAssertTrue(store.complete(first)); XCTAssertTrue(store.complete(first))
        XCTAssertEqual(store.attempts.count, 1)
        XCTAssertEqual(store.weakSpots(courseID: test.courseID).count, test.questions.count)
        XCTAssertEqual(store.reviewTest(courseID: test.courseID)?.questions.count, 5)
        XCTAssertTrue(store.complete(finished(test, correct: true, date: now.addingTimeInterval(5))))
        XCTAssertEqual(store.weakSpots(courseID: test.courseID).count, 0)
        XCTAssertTrue(store.reviewItems.allSatisfy { $0.dueAt > now && $0.correctStreak == 1 })
        XCTAssertNil(store.reviewTest(courseID: test.courseID))
    }

    func testDailyMixContainsDueAndNewQuestionsWithinChosenTime() throws {
        let store = StudyProgressStore(directory: directory(), userID: { nil }, observeAuth: false, sync: nil)
        let now = Date()
        _ = store.complete(finished(test, correct: false, date: now))
        let mix = try XCTUnwrap(store.reviewTest(courseID: test.courseID, minutes: 10, daily: true, now: now))
        XCTAssertEqual(mix.questions.count, 5)
        XCTAssertEqual(mix.questions.filter { test.questions.contains($0) }.count, 3)
        XCTAssertEqual(Set(mix.questions.map(\.id)).count, 5)
        XCTAssertEqual(store.reviewTest(courseID: test.courseID, minutes: 5, daily: true, now: now)?.questions.count, 2)
    }

    func testUnansweredQuestionsBecomeReviewAndRetriedSubsetKeepsOtherMistakes() throws {
        let store = StudyProgressStore(directory: directory(), userID: { nil }, observeAuth: false, sync: nil)
        var session = APTestSession(test: test)
        _ = session.submit()
        XCTAssertTrue(store.complete(SavedStudyRound(test: test, session: session, attemptID: UUID(), updatedAt: Date(timeIntervalSince1970: 10))))
        let one = APPracticeTest(id: "one", title: "Focused review", courseID: test.courseID, summary: "", questions: [test.questions[0]])
        XCTAssertTrue(store.complete(finished(one, correct: true, date: Date(timeIntervalSince1970: 20))))
        XCTAssertEqual(store.weakSpots(courseID: test.courseID).count, 4)
    }

    func testAccountsAndGuestHaveSeparateFilesAndOfflineSets() throws {
        let path = directory()
        var uid: String? = "alpha"
        let store = StudyProgressStore(directory: path, userID: { uid }, observeAuth: false, sync: nil)
        _ = store.complete(finished(test, correct: false))
        let set = ImportedStudySet.preview(selection: SourceStudySelection(subject: "Science", field: "Biology", courseID: test.courseID), questionCount: 20)
        XCTAssertTrue(store.saveOffline(set))
        uid = "beta"; store.receiveAuthState(uid)
        XCTAssertTrue(store.rounds.isEmpty); XCTAssertTrue(store.attempts.isEmpty); XCTAssertTrue(store.offlineSets.isEmpty)
        uid = nil; store.receiveAuthState(uid)
        XCTAssertTrue(store.attempts.isEmpty)
        uid = "alpha"; store.receiveAuthState(uid)
        XCTAssertEqual(store.attempts.count, 1)
        XCTAssertTrue(store.hasOfflineSet(set.id))
        XCTAssertEqual(store.offlineSets.first?.questions.count, 20)
        store.removeOffline(set.id)
        let restored = StudyProgressStore(directory: path, userID: { "alpha" }, observeAuth: false, sync: nil)
        XCTAssertFalse(restored.hasOfflineSet(set.id))
        XCTAssertEqual(restored.attempts.count, 1)
    }

    func testFailedSyncKeepsPendingChangesAndRetryUploadsWithoutDuplicateAttempt() async {
        let sync = MemoryProgressSync()
        sync.fails = true
        let path = directory()
        let store = StudyProgressStore(directory: path, userID: { "student" }, observeAuth: false, sync: sync, automaticallySync: false)
        let round = finished(test, correct: false)
        _ = store.complete(round)
        await store.synchronize()
        XCTAssertEqual(store.pendingCount, 2)
        XCTAssertNotNil(store.errorMessage)
        sync.fails = false
        await store.synchronize()
        XCTAssertEqual(store.pendingCount, 0)
        XCTAssertEqual(sync.records.count, 2)
        let anotherDevice = StudyProgressStore(directory: directory(), userID: { "student" }, observeAuth: false, sync: sync, automaticallySync: false)
        await anotherDevice.synchronize()
        XCTAssertEqual(anotherDevice.attempts.count, 1)
        XCTAssertEqual(anotherDevice.savedRound(for: test)?.session, round.session)
        await anotherDevice.synchronize()
        XCTAssertEqual(anotherDevice.attempts.count, 1)
    }

    func testClockSkewCreatesExplicitConflictAndMalformedRecordIsIgnored() async {
        let sync = MemoryProgressSync()
        let store = StudyProgressStore(directory: directory(), userID: { "student" }, observeAuth: false, sync: sync, automaticallySync: false)
        let old = finished(test, correct: false, date: Date(timeIntervalSince1970: 10))
        _ = store.saveRound(old)
        let newest = finished(test, correct: true, date: Date(timeIntervalSince1970: 20))
        let id = StudyProgressDocument.key("round", test.id)
        sync.records[id] = StudyProgressDocument(id: id, kind: "round", updatedAt: newest.updatedAt, payload: try! JSONEncoder().encode(newest))
        sync.records["bad"] = StudyProgressDocument(id: "bad", kind: "round", updatedAt: Date(), payload: Data("bad".utf8))
        await store.synchronize()
        XCTAssertEqual(store.savedRound(for: test)?.session.score, 0)
        XCTAssertEqual(store.pendingCount, 1)
        XCTAssertEqual(store.conflicts.count, 1)
        XCTAssertTrue(store.resolveConflict(id: id, useDeviceVersion: false))
        XCTAssertEqual(store.savedRound(for: test)?.session.score, 5)
        XCTAssertEqual(store.pendingCount, 0)
    }

    func testEditDuringUploadStaysQueuedUntilNextSync() async {
        let sync = MemoryProgressSync()
        let store = StudyProgressStore(directory: directory(), userID: { "student" }, observeAuth: false, sync: sync, automaticallySync: false)
        let old = finished(test, correct: false, date: Date(timeIntervalSince1970: 10))
        let updated = finished(test, correct: true, date: Date(timeIntervalSince1970: 20))
        _ = store.saveRound(old)
        sync.onUpload = { _ = store.saveRound(updated) }
        await store.synchronize()
        XCTAssertEqual(store.pendingCount, 1)
        XCTAssertEqual(store.savedRound(for: test)?.session.score, 5)
        await store.synchronize()
        XCTAssertEqual(store.pendingCount, 0)
    }

    func testAccountSwitchDuringFetchDiscardsPreviousAccountsReply() async {
        let sync = MemoryProgressSync()
        var uid: String? = "alpha"
        let store = StudyProgressStore(directory: directory(), userID: { uid }, observeAuth: false, sync: sync, automaticallySync: false)
        let round = finished(test, correct: false)
        let id = StudyProgressDocument.key("round", test.id)
        sync.records[id] = StudyProgressDocument(id: id, kind: "round", updatedAt: round.updatedAt, payload: try! JSONEncoder().encode(round))
        sync.onFetch = { uid = "beta"; store.receiveAuthState(uid) }
        await store.synchronize()
        XCTAssertTrue(store.rounds.isEmpty)
        XCTAssertEqual(store.activeUserID, "beta")
        XCTAssertFalse(store.isSyncing)
    }

    func testDiskFailureDuringDownloadKeepsErrorAndDoesNotClaimOfflineAvailability() async throws {
        let path = directory()
        let sync = MemoryProgressSync()
        let store = StudyProgressStore(directory: path, userID: { "student" }, observeAuth: false, sync: sync, automaticallySync: false)
        XCTAssertTrue(FileManager.default.createFile(atPath: path.path, contents: Data()))
        let set = ImportedStudySet.preview(selection: SourceStudySelection(subject: "Science", field: "Biology", courseID: test.courseID))
        let id = StudyProgressDocument.key("set", set.id.uuidString)
        sync.records[id] = StudyProgressDocument(id: id, kind: "set", updatedAt: Date(), payload: try JSONEncoder().encode(set))
        await store.synchronize()
        XCTAssertTrue(store.offlineSets.isEmpty)
        XCTAssertTrue(store.errorMessage?.contains("couldn't be saved on this device") == true)
    }

    func testCanceledAutomaticSyncCannotClearReplacementTask() async {
        let sync = ControlledProgressSync()
        var uid: String? = "alpha"
        let store = StudyProgressStore(directory: directory(), userID: { uid }, observeAuth: false, sync: sync)
        _ = store.saveRound(finished(test, correct: false))
        await fulfillment(of: [sync.alphaStarted], timeout: 2)
        uid = "beta"; store.receiveAuthState(uid)
        _ = store.saveRound(finished(test, correct: true))
        await fulfillment(of: [sync.betaStarted], timeout: 2)
        sync.finish("alpha")
        for _ in 0..<20 { await Task.yield() }
        XCTAssertTrue(store.isSyncing)
        XCTAssertEqual(sync.fetchCount, 2)
        sync.finish("beta")
        await fulfillment(of: [sync.betaUploaded], timeout: 2)
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(store.pendingCount, 0)
        XCTAssertEqual(sync.fetchCount, 2)
        XCTAssertFalse(store.isSyncing)
    }

    func testLateAuthCallbackCannotExposePreviousAccountsProgress() {
        var uid: String? = "alpha"
        let store = StudyProgressStore(directory: directory(), userID: { uid }, observeAuth: false, sync: nil)
        _ = store.complete(finished(test, correct: false))
        uid = "beta"; store.receiveAuthState(uid)
        store.receiveAuthState("alpha")
        XCTAssertEqual(store.activeUserID, "beta")
        XCTAssertTrue(store.attempts.isEmpty)
    }

    func testDirectAccountSwitchPreventsWritingIntoPreviousAccount() {
        var uid: String? = "alpha"
        let store = StudyProgressStore(directory: directory(), userID: { uid }, observeAuth: false, sync: nil)
        uid = "beta"
        XCTAssertFalse(store.complete(finished(test, correct: false)))
        XCTAssertTrue(store.attempts.isEmpty)
        XCTAssertEqual(store.activeUserID, "beta")
    }
    func testRegressingOrConflictingAcknowledgmentKeepsLocalProgressQueued() async throws {
        for conflictingSameDate in [false, true] {
            let sync = MemoryProgressSync()
            let store = StudyProgressStore(directory: directory(), userID: { "student" }, observeAuth: false, sync: sync, automaticallySync: false)
            let date = Date(timeIntervalSince1970: 1_800_000_000)
            let local = finished(test, correct: true, date: date)
            let older = finished(test, correct: false, date: conflictingSameDate ? date : date.addingTimeInterval(-100), id: local.attemptID)
            let payload = try JSONEncoder().encode(older)
            sync.acknowledgment = { document in
                StudyProgressDocument(id: document.id, kind: document.kind, updatedAt: older.updatedAt, payload: payload)
            }
            XCTAssertTrue(store.saveRound(local))
            await store.synchronize()
            XCTAssertEqual(store.savedRound(for: test), local)
            XCTAssertEqual(store.pendingCount, 1)
            XCTAssertNotNil(store.errorMessage)
            sync.acknowledgment = nil
            sync.records = [:]
            XCTAssertTrue(store.resolveConflict(id: StudyProgressDocument.key("round", test.id), useDeviceVersion: true))
            await store.synchronize()
            XCTAssertEqual(store.pendingCount, 0)
            XCTAssertEqual(store.savedRound(for: test), local)
        }
    }

    func testMalformedRoundTextAndTimestampCannotEnterSavedProgress() {
        let store = StudyProgressStore(directory: directory(), userID: { nil }, observeAuth: false, sync: nil)
        let question = APTestQuestion(id: "bad", unitNumber: 1, prompt: "a" + String(repeating: "\u{0301}", count: 4_001), options: ["A", "B", "C", "D"], correctOptionIndex: 0, explanation: "Explanation")
        let malformed = APPracticeTest(id: "invalid", title: "Invalid", courseID: test.courseID, summary: "", questions: [question])
        XCTAssertFalse(store.saveRound(finished(malformed, correct: true)))
        XCTAssertFalse(store.saveRound(finished(test, correct: true, date: Date(timeIntervalSince1970: .infinity))))
        XCTAssertTrue(store.rounds.isEmpty)
    }

    func testOversizedLocalFileIsPreservedAndNeverOverwrittenByNewRound() throws {
        let path = directory()
        try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
        let file = path.appendingPathComponent(StudyProgressDocument.key("account", "student") + ".json")
        XCTAssertTrue(FileManager.default.createFile(atPath: file.path, contents: Data()))
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: 30_000_001)
        try handle.close()
        let store = StudyProgressStore(directory: path, userID: { "student" }, observeAuth: false, sync: nil)
        XCTAssertNotNil(store.errorMessage)
        XCTAssertFalse(store.saveRound(finished(test, correct: true)))
        XCTAssertEqual(try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, 30_000_001)
    }

    func testRevisionTransactionsIgnoreDeviceClocksAndReplayIdenticalMutation() throws {
        let id = StudyProgressDocument.key("checkpoint", "round")
        let future = StudyProgressDocument(id: id, kind: "checkpoint", updatedAt: Date(timeIntervalSince1970: 9_000_000_000), payload: Data("1".utf8), mutationID: UUID())
        let first = try StudyProgressRevision.accept(future, existing: nil)
        XCTAssertEqual(first.version, 1)
        XCTAssertEqual(try StudyProgressRevision.accept(future, existing: first), first)
        var behind = StudyProgressDocument(id: id, kind: "checkpoint", updatedAt: Date(timeIntervalSince1970: 1), payload: Data("2".utf8), serverRevision: 1, mutationID: UUID())
        let second = try StudyProgressRevision.accept(behind, existing: first)
        XCTAssertEqual(second.version, 2)
        XCTAssertEqual(second.payload, Data("2".utf8))
        behind.mutationID = UUID()
        XCTAssertEqual(try StudyProgressRevision.accept(behind, existing: second), second, "A stale base cannot overwrite a later accepted edit.")
        var inconsistentRetry = future
        inconsistentRetry.mutationID = second.mutationID
        XCTAssertThrowsError(try StudyProgressRevision.accept(inconsistentRetry, existing: second))
    }

    func testConflictSurvivesRelaunchAndChosenLocalVersionRetriesAgainstServerRevision() async throws {
        let sync = MemoryProgressSync()
        let path = directory()
        let first = StudyProgressStore(directory: path, userID: { "student" }, observeAuth: false, sync: sync, automaticallySync: false)
        let local = finished(test, correct: false, date: Date(timeIntervalSince1970: 9_000_000_000))
        XCTAssertTrue(first.saveRound(local))
        let remote = finished(test, correct: true, date: Date(timeIntervalSince1970: 1))
        let id = StudyProgressDocument.key("round", test.id)
        sync.records[id] = StudyProgressDocument(id: id, kind: "round", updatedAt: remote.updatedAt, payload: try JSONEncoder().encode(remote), serverRevision: 7, mutationID: UUID())
        await first.synchronize()
        XCTAssertEqual(first.conflicts.count, 1)
        XCTAssertEqual(first.savedRound(for: test), local)
        let resumed = StudyProgressStore(directory: path, userID: { "student" }, observeAuth: false, sync: sync, automaticallySync: false)
        XCTAssertEqual(resumed.conflicts.count, 1)
        XCTAssertTrue(resumed.resolveConflict(id: id, useDeviceVersion: true))
        await resumed.synchronize()
        XCTAssertEqual(resumed.pendingCount, 0)
        XCTAssertEqual(sync.records[id]?.version, 8)
        XCTAssertEqual(resumed.savedRound(for: test), local)
    }

    func testPaginationFetchesBeyondFiveHundredAndRejectsRepeatedCursor() async throws {
        var calls = 0
        let documents = try await StudyProgressPagination.collect { cursor in
            let start = Int(cursor ?? "0")!
            let stop = min(start + 50, 623)
            calls += 1
            return StudyProgressPage(documents: (start..<stop).map { index in
                StudyProgressDocument(id: StudyProgressDocument.key("checkpoint", String(index)), kind: "checkpoint", updatedAt: Date(), payload: Data("true".utf8))
            }, nextCursor: stop < 623 ? String(stop) : nil)
        }
        XCTAssertEqual(documents.count, 623)
        XCTAssertEqual(calls, 13)
        do {
            _ = try await StudyProgressPagination.collect { _ in StudyProgressPage(documents: [], nextCursor: "same") }
            XCTFail("A repeated cursor must not loop forever")
        } catch {}
    }

    func testErasureRemovesOnlyAccountDataInvalidatesPendingAndBlocksOldEditors() async throws {
        let path = directory()
        var uid: String? = "alpha"
        let sync = MemoryProgressSync()
        let store = StudyProgressStore(directory: path, userID: { uid }, observeAuth: false, sync: sync, automaticallySync: false)
        XCTAssertTrue(store.saveRound(finished(test, correct: false)))
        uid = "beta"; store.receiveAuthState(uid)
        XCTAssertTrue(store.saveRound(finished(test, correct: true)))
        uid = "alpha"; store.receiveAuthState(uid)
        sync.onFetch = { try! store.eraseLocalAccountData(userID: "alpha") }
        await store.synchronize()
        XCTAssertTrue(store.rounds.isEmpty)
        XCTAssertEqual(store.pendingCount, 0)
        XCTAssertFalse(store.saveRound(finished(test, correct: false)))
        XCTAssertFalse(FileManager.default.fileExists(atPath: path.appendingPathComponent(StudyProgressDocument.key("account", "alpha") + ".json").path))
        uid = "beta"; store.receiveAuthState(uid)
        XCTAssertEqual(store.savedRound(for: test)?.session.score, 5)
    }

}

private final class MemoryProgressSync: StudyProgressSyncing {
    var records: [String: StudyProgressDocument] = [:]
    var fails = false
    var onFetch: (@MainActor () -> Void)?
    var onUpload: (@MainActor () -> Void)?
    var acknowledgment: ((StudyProgressDocument) -> StudyProgressDocument)?
    func fetch(userID: String) async throws -> [StudyProgressDocument] {
        if fails { throw URLError(.notConnectedToInternet) }
        let callback = onFetch; onFetch = nil
        await callback?()
        return Array(records.values)
    }
    func upload(_ document: StudyProgressDocument, userID: String) async throws -> StudyProgressDocument {
        if fails { throw URLError(.notConnectedToInternet) }
        let callback = onUpload; onUpload = nil
        await callback?()
        let accepted = try StudyProgressRevision.accept(document, existing: records[document.id])
        records[document.id] = accepted
        return acknowledgment?(document) ?? accepted
    }
}

@MainActor private final class ControlledProgressSync: StudyProgressSyncing {
    let alphaStarted = XCTestExpectation(description: "alpha sync started")
    let betaStarted = XCTestExpectation(description: "beta sync started")
    let betaUploaded = XCTestExpectation(description: "beta changes uploaded")
    private var waiting: [String: CheckedContinuation<[StudyProgressDocument], Error>] = [:]
    var fetchCount = 0
    func fetch(userID: String) async throws -> [StudyProgressDocument] {
        fetchCount += 1
        return try await withCheckedThrowingContinuation { continuation in
            waiting[userID] = continuation
            if userID == "alpha" { alphaStarted.fulfill() } else { betaStarted.fulfill() }
        }
    }
    func finish(_ userID: String) { waiting.removeValue(forKey: userID)?.resume(returning: []) }
    func upload(_ document: StudyProgressDocument, userID: String) async throws -> StudyProgressDocument {
        if userID == "beta" { betaUploaded.fulfill() }
        return try StudyProgressRevision.accept(document, existing: nil)
    }
}


final class HistoryStorageTests: XCTestCase {
    private func entry(text: String = "Saved material", created: Double = 1) -> [String: Any] {
        ["field": "Biology", "text": text, "question": "Topic", "docType": "txt", "questionType": "Notes", "questionTopic": "Cells", "date": "Display date", "createdAt": created]
    }
    func testIndividualEntriesHaveIndependentBoundsAndStableIdentity() throws {
        let large = String(repeating: "x", count: 80_000)
        let entries = try (0..<20).map { index in
            try HistoryEntrySchema.payload(entry(text: large, created: Double(index)), id: "result-\(index)", subject: "Science")
        }
        XCTAssertGreaterThan(try entries.reduce(0) { $0 + (try JSONSerialization.data(withJSONObject: $1).count) }, 1_048_576)
        XCTAssertTrue(entries.allSatisfy { (try? JSONSerialization.data(withJSONObject: $0).count) ?? Int.max < 500_000 })
        let decoded = try XCTUnwrap(HistoryEntrySchema.decode(entries[0], id: "result-0"))
        XCTAssertTrue(decoded.isIndividualEntry)
        XCTAssertEqual(decoded.id, "result-0")
        XCTAssertEqual(decoded.subject, "Science")
        XCTAssertEqual(decoded.text, large)
        XCTAssertThrowsError(try HistoryEntrySchema.payload(entry(text: String(repeating: "x", count: 256_001)), id: "id", subject: "Science"))
        XCTAssertThrowsError(try HistoryEntrySchema.payload(entry(), id: "bad/path", subject: "Science"))
        XCTAssertNoThrow(try HistoryEntrySchema.payload(entry(created: 0), id: "id", subject: String(repeating: "é", count: 100)))
        XCTAssertNoThrow(try HistoryEntrySchema.payload(entry(created: Double(100_000_000_000).nextDown), id: "id", subject: "Science"))
        XCTAssertThrowsError(try HistoryEntrySchema.payload(entry(), id: "id", subject: String(repeating: "x", count: 201)))
        for created in [-Double.leastNonzeroMagnitude, 100_000_000_000, Double.infinity, Double.nan] {
            XCTAssertThrowsError(try HistoryEntrySchema.payload(entry(created: created), id: "id", subject: "Science"))
        }
    }
    func testLegacyAndIndividualHistoryMergeWithoutDeletingOrDuplicatingOriginals() throws {
        let legacy = docInfo(data: entry(), key: "same", subjecID: "Science")
        let modern = try XCTUnwrap(HistoryEntrySchema.decode(HistoryEntrySchema.payload(entry(created: 5), id: "same", subject: "Science"), id: "same"))
        let other = docInfo(data: entry(created: 3), key: "different", subjecID: "Science")
        let merged = HistoryEntrySchema.merge(legacy: [legacy, other], individual: [modern, modern])
        XCTAssertEqual(merged.map(\.id), ["same", "different"])
        XCTAssertTrue(merged[0].isIndividualEntry)
        XCTAssertFalse(merged[1].isIndividualEntry)
        let oldSubject = String(repeating: "x", count: 201)
        let recovered = docInfo(data: entry(created: -1), key: "recovered", subjecID: oldSubject)
        XCTAssertEqual(HistoryEntrySchema.merge(legacy: [recovered], individual: []).first?.subject, oldSubject)
        var priorIndividual = entry(created: -1)
        priorIndividual["schemaVersion"] = 1; priorIndividual["subject"] = oldSubject
        XCTAssertNotNil(HistoryEntrySchema.decode(priorIndividual, id: "recovered"))
    }
    func testSourceSetEntryPreservesGeneratedContentWithoutAddingOriginals() throws {
        var value = entry()
        value["docType"] = "sourceStudySet"
        value["sourceImages"] = "must not persist"
        value["sourceDraft"] = "must not persist"
        let result = try HistoryEntrySchema.payload(value, id: UUID().uuidString, subject: "Science")
        XCTAssertNil(result["sourceImages"])
        XCTAssertNil(result["sourceDraft"])
        XCTAssertEqual(result["schemaVersion"] as? Int, 1)
    }
}


@MainActor final class OfflineMathRendererTests: XCTestCase {
    func testBundleServesOnlyPinnedAssetsAndRejectsTraversalAndRemoteURLs() throws {
        let assets = StudyMathAssetHandler(document: "<p>Local content</p>")
        XCTAssertEqual(try assets.asset(for: StudyMathAssetHandler.documentURL).mimeType, "text/html")
        let script = try assets.asset(for: URL(string: "studyai-math://renderer/MathJax/tex-chtml.js")!)
        XCTAssertGreaterThan(script.data.count, 100_000)
        XCTAssertEqual(script.mimeType, "application/javascript")
        let font = try assets.asset(for: URL(string: "studyai-math://renderer/MathJax/output/chtml/fonts/woff-v2/MathJax_Main-Regular.woff")!)
        XCTAssertEqual(font.mimeType, "font/woff")
        for url in ["https://cdn.jsdelivr.net/npm/mathjax@3.2.2/es5/tex-chtml.js", "file:///etc/passwd",
                    "studyai-math://renderer/MathJax/%2e%2e/Config.plist", "studyai-math://renderer/MathJax/loader.js",
                    "studyai-math://other/MathJax/tex-chtml.js", "studyai-math://renderer/MathJax/tex-chtml.js?redirect=https://example.com"] {
            XCTAssertThrowsError(try assets.asset(for: URL(string: url)!))
        }
    }

    func testFormulaTypesetsUsingBundledScriptAndFontsWhileNetworkIsBlocked() async throws {
        let webView = StudyContentWebView(content: #"Find $x^2 + \frac{1}{2}$ and $\sum_{n=1}^{5} n$. <img src='https://example.com/private'>"#, format: .formulaText)
        let controller = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = controller
        webView.frame = window.bounds
        controller.view.addSubview(webView)
        window.makeKeyAndVisible()
        defer { webView.stopLoading(); window.isHidden = true }
        for _ in 0..<150 {
            if webView.isReadyForExport { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertTrue(webView.isReadyForExport, "Bundled MathJax must finish typesetting and load fonts without HTTP access.")
        XCTAssertFalse(webView.configuration.websiteDataStore.isPersistent)
        let count = try await javascript("return document.querySelectorAll('mjx-container[jax=CHTML]').length;", in: webView)
        XCTAssertEqual((count as? NSNumber)?.intValue, 2)
        XCTAssertTrue(webView.mathAssets.servedPaths.contains("/MathJax/tex-chtml.js"))
        XCTAssertTrue(webView.mathAssets.servedPaths.contains { $0.hasSuffix(".woff") })
        XCTAssertTrue(webView.mathAssets.servedPaths.contains("/MathJax/output/chtml/fonts/woff-v2/MathJax_Main-Regular.woff"))
        let loadedFonts = try await javascript("return Array.from(document.fonts).filter(font => font.status === 'loaded').map(font => font.family);", in: webView) as? [String]
        XCTAssertTrue(loadedFonts?.contains("MJXTEX") == true, "The browser must decode the bundled math font, not merely create math markup.")
        let result = try await javascript("""
            let blocked = false;
            try { await fetch('https://example.com/should-never-be-requested'); } catch (error) { blocked = true; }
            return {blocked, images: document.querySelectorAll('img').length,
                    policy: document.querySelector('meta[http-equiv="Content-Security-Policy"]').content};
            """, in: webView) as? [String: Any]
        XCTAssertEqual(result?["blocked"] as? Bool, true)
        XCTAssertEqual(result?["images"] as? Int, 0)
        XCTAssertTrue((result?["policy"] as? String)?.contains("connect-src 'none'") == true)
        XCTAssertFalse((result?["policy"] as? String)?.contains("https:") == true)
        XCTAssertFalse(StudyContentRenderer.allowsNavigation(to: URL(string: "https://example.com"), isMainFrame: true, isInitialLoad: false))
    }

    private func javascript(_ script: String, in view: StudyContentWebView) async throws -> Any {
        try await withCheckedThrowingContinuation { continuation in
            view.callAsyncJavaScript(script, arguments: [:], in: nil, in: .page) { continuation.resume(with: $0) }
        }
    }
}
