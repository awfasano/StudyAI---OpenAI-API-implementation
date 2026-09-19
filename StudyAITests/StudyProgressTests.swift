import XCTest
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

    func testNewerRemoteRoundWinsAndMalformedRecordIsIgnored() async {
        let sync = MemoryProgressSync()
        let store = StudyProgressStore(directory: directory(), userID: { "student" }, observeAuth: false, sync: sync, automaticallySync: false)
        let old = finished(test, correct: false, date: Date(timeIntervalSince1970: 10))
        _ = store.saveRound(old)
        let newest = finished(test, correct: true, date: Date(timeIntervalSince1970: 20))
        let id = StudyProgressDocument.key("round", test.id)
        sync.records[id] = StudyProgressDocument(id: id, kind: "round", updatedAt: newest.updatedAt, payload: try! JSONEncoder().encode(newest))
        sync.records["bad"] = StudyProgressDocument(id: "bad", kind: "round", updatedAt: Date(), payload: Data("bad".utf8))
        await store.synchronize()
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
        records[document.id] = document
        return acknowledgment?(document) ?? document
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
        return document
    }
}
