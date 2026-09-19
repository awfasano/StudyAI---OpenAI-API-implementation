import XCTest
import FirebaseFunctions
@testable import StudyAI

@MainActor final class SharedStudyPackTests: XCTestCase {
    private let libraryID = String(repeating: "a", count: 32)
    private let packID = "11111111-1111-4111-8111-111111111111"

    func testGeneratedImportIncludesOnlyReviewedGeneratedContent() throws {
        let source = ImportedStudySet(selection: SourceStudySelection(subject: "Science", field: "Biology", courseID: "ap-biology"),
            title: "Membranes", summary: "A selectively permeable barrier.", keyPoints: ["Transport matters", "Compare gradients", "Check controls"],
            flashcards: (0..<5).map { ImportedStudyFlashcard(question: "Question \($0)", answer: "Answer \($0)") },
            questions: (0..<10).map { ImportedStudyQuestion(prompt: "Prompt \($0)", options: ["A", "B", "C", "D"], correctOptionIndex: 0, explanation: "The first option follows from the notes.") })
        let draft = SharedPackDraft(studySet: source)
        XCTAssertEqual(draft.expectedVersion, 0)
        XCTAssertEqual(draft.content.cards.count, 5)
        XCTAssertEqual(draft.content.questions.count, 10)
        XCTAssertTrue(draft.content.notes.contains(source.summary))
        let payload = try draft.content.payload()
        XCTAssertEqual(Set(payload.keys), ["schemaVersion", "title", "notes", "cards", "questions"])
        let text = String(decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self)
        for excluded in ["jpegData", "sourceDraft", "createdAt", "selection", "userID"] { XCTAssertFalse(text.contains(excluded)) }
    }

    func testContentValidationRejectsUnsafeMalformedAndOversizedInputs() throws {
        var values: [SharedPackContent] = []
        var value = validContent(); value.schemaVersion = 2; values.append(value)
        value = validContent(); value.title = "<script>bad</script>"; values.append(value)
        value = validContent(); value.notes = String(repeating: "x", count: 12_001); values.append(value)
        value = validContent(); value.cards[0].answer = ""; values.append(value)
        value = validContent(); value.questions[0].correctOptionIndex = 4; values.append(value)
        value = validContent(); value.questions[0].options = ["A", "a", "B", "C"]; values.append(value)
        value = validContent(); value.questions[0].id = value.cards[0].id; values.append(value)
        value = validContent(); value.questions = Array(repeating: value.questions[0], count: 21); values.append(value)
        value = validContent(); value.notes = ""; value.cards = []; value.questions = []; values.append(value)
        for invalid in values { XCTAssertThrowsError(try invalid.validate()) }
        value = validContent(); value.notes = "If x < 5, explain why x = 4 works."; XCTAssertNoThrow(try value.validate())
    }

    func testSaveRetriesReuseIDsVersionAndContentWithoutDiscardingDraft() async throws {
        var draft = SharedPackDraft(); draft.id = packID; draft.content = validContent()
        let client = PackImmediateClient([.failure(NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut)), .success(try payload(content: draft.content))])
        let store = makeStore(client)
        let failed = await store.save(draft)
        XCTAssertFalse(failed); XCTAssertNotNil(store.errorMessage)
        let succeeded = await store.save(draft)
        XCTAssertTrue(succeeded)
        XCTAssertEqual(client.requests.count, 2)
        XCTAssertEqual(client.requests.map { $0.name }, ["sharedPackSave", "sharedPackSave"])
        XCTAssertEqual(client.requests[0].data["requestID"] as? String, client.requests[1].data["requestID"] as? String)
        XCTAssertEqual(client.requests[0].data["expectedVersion"] as? Int, 0)
        XCTAssertEqual(client.requests[0].data["libraryID"] as? String, libraryID)
        XCTAssertEqual(store.pack?.content, draft.content)
        XCTAssertNil(store.errorMessage)
        let edit = SharedPackDraft(pack: try XCTUnwrap(store.pack))
        XCTAssertEqual(edit.id, packID); XCTAssertEqual(edit.expectedVersion, 1)
        XCTAssertNotEqual(edit.requestID, draft.requestID)
    }

    func testResponseValidationRejectsFutureSchemasAndIncorrectPackIDs() async throws {
        var future = validContent(); future.schemaVersion = 2
        let raw = try JSONSerialization.jsonObject(with: JSONEncoder().encode(future)) as! [String: Any]
        var row = try packObject(content: validContent()); row["content"] = raw
        var wrongID = try packObject(content: validContent()); wrongID["id"] = UUID().uuidString.lowercased()
        let client = PackImmediateClient([.success(["pack": row]), .success(["pack": wrongID]), .success(["pack": ["id": packID]])])
        let store = makeStore(client)
        for _ in 0..<3 { await store.open(packID); XCTAssertNil(store.pack); XCTAssertNotNil(store.errorMessage) }
    }

    func testAccountSwitchDropsPrivateResponseAndCannotPublishPreviousAccountsDraft() async throws {
        var uid: String? = "alice"
        let started = expectation(description: "Pack request")
        let client = PackHoldingClient { started.fulfill() }
        let store = SharedStudyPackStore(libraryID: libraryID, courseID: "ap-biology", client: client, userID: { uid }, observeAuth: false)
        var draft = SharedPackDraft(); draft.id = packID; draft.content = validContent()
        store.receiveAuthState("alice"); XCTAssertEqual(store.accountRevision, 0)
        let task = Task { await store.save(draft) }
        await fulfillment(of: [started], timeout: 2)
        uid = "bob"; store.receiveAuthState(uid)
        XCTAssertTrue(store.requiresReopen); XCTAssertEqual(store.accountRevision, 1)
        client.complete(try payload(content: draft.content))
        let accepted = await task.value
        XCTAssertFalse(accepted); XCTAssertNil(store.pack); XCTAssertFalse(store.isBusy)
        let attempted = await store.save(draft)
        XCTAssertFalse(attempted); XCTAssertEqual(client.calls, 1)
    }

    func testPermissionLossClearsPrivatePackAndInvalidatesRoutes() async throws {
        let client = PackImmediateClient([.success(try payload(content: validContent())), .failure(NSError(domain: FunctionsErrorDomain, code: FunctionsErrorCode.permissionDenied.rawValue))])
        let store = makeStore(client)
        await store.open(packID)
        let pack = try XCTUnwrap(store.pack)
        _ = await store.report(pack: pack, targetID: "pack", reason: "confusing", detail: "Please explain.", requestID: UUID().uuidString)
        XCTAssertNil(store.pack); XCTAssertTrue(store.requiresReopen); XCTAssertEqual(store.accountRevision, 1)
    }

    func testUndeployedEndpointShowsHonestErrorAndDoesNotInventContent() async {
        let client = PackImmediateClient([.failure(NSError(domain: FunctionsErrorDomain, code: FunctionsErrorCode.notFound.rawValue))])
        let store = makeStore(client)
        await store.refresh()
        XCTAssertTrue(store.packs.isEmpty)
        XCTAssertTrue(store.errorMessage?.contains("aren't available") == true)
        XCTAssertFalse(store.isBusy)
    }

    func testReportAndResolutionUseExplicitTargetVersionAndStableRetryID() async throws {
        let response = try payload(content: validContent())
        let client = PackImmediateClient([.success(response), .success(response), .success(response)])
        let store = makeStore(client)
        await store.open(packID)
        let pack = try XCTUnwrap(store.pack)
        let request = UUID().uuidString
        let reported = await store.report(pack: pack, targetID: pack.content.questions[0].id, reason: "incorrect", detail: "Check the answer.", requestID: request)
        XCTAssertTrue(reported)
        XCTAssertEqual(client.requests[1].name, "sharedPackReport")
        XCTAssertEqual(client.requests[1].data["requestID"] as? String, request.lowercased())
        XCTAssertEqual(client.requests[1].data["expectedVersion"] as? Int, 1)
        XCTAssertEqual(client.requests[1].data["targetID"] as? String, pack.content.questions[0].id)
        let resolved = await store.resolve(pack: pack, reportID: String(repeating: "a", count: 64), resolution: "Corrected the explanation.")
        XCTAssertTrue(resolved)
        XCTAssertEqual(client.requests[2].name, "sharedPackResolve")
        XCTAssertEqual(client.requests[2].data["expectedVersion"] as? Int, 1)
    }

    func testReplacedFeedbackRequestsRefreshWithoutDiscardingPack() async throws {
        let client = PackImmediateClient([.success(try payload(content: validContent())),
            .failure(NSError(domain: FunctionsErrorDomain, code: FunctionsErrorCode.notFound.rawValue))])
        let store = makeStore(client)
        await store.open(packID)
        let pack = try XCTUnwrap(store.pack)
        let resolved = await store.resolve(pack: pack, reportID: String(repeating: "a", count: 64), resolution: "The explanation was clarified.")
        XCTAssertFalse(resolved)
        XCTAssertEqual(store.pack, pack)
        XCTAssertTrue(store.errorMessage?.contains("feedback changed") == true)
        XCTAssertTrue(store.errorMessage?.contains("refresh") == true)
        XCTAssertFalse(store.requiresReopen)
        XCTAssertFalse(store.isBusy)
    }

    func testFeedbackTargetIdentifiesContentAndHandlesRemovedItems() async throws {
        let client = PackImmediateClient([.success(try payload(content: validContent()))])
        let store = makeStore(client)
        await store.open(packID)
        let pack = try XCTUnwrap(store.pack)
        XCTAssertEqual(pack.reportTargetLabel("pack"), "Pack notes or overall content")
        XCTAssertEqual(pack.reportTargetLabel(pack.content.cards[0].id), "Card 1: What controls transport?")
        XCTAssertEqual(pack.reportTargetLabel(pack.content.questions[0].id), "Question 1: Which structure regulates entry?")
        XCTAssertEqual(pack.reportTargetLabel(UUID().uuidString.lowercased()), "Item removed since this report")
    }

    func testQuizAndCardPracticePreserveContentAndStableVersionedIdentity() async throws {
        let client = PackImmediateClient([.success(try payload(content: validContent()))])
        let store = makeStore(client); await store.open(packID)
        let pack = try XCTUnwrap(store.pack)
        XCTAssertEqual(pack.practiceCards.count, 1)
        XCTAssertEqual(pack.practiceCards[0].answer, pack.content.cards[0].answer)
        XCTAssertTrue(pack.practiceCards[0].id.contains(pack.id))
        let test = pack.practiceTest(courseID: "ap-biology")
        XCTAssertTrue(test.id.contains("v1")); XCTAssertEqual(test.questions.count, 1)
        var session = APTestSession(test: test)
        session.select(optionIndex: 0, forQuestionID: test.questions[0].id)
        XCTAssertTrue(session.submit()); XCTAssertEqual(session.score, 1)
    }

    func testListRejectsDuplicateIdentifiersNegativeReportsAndInvalidTitles() async throws {
        let valid = try packObject(content: validContent())
        var negative = valid; negative["reportCount"] = -1
        var badTitle = valid; badTitle["title"] = "<script>wrong</script>"
        let client = PackImmediateClient([
            .success(["packs": [valid]]), .success(["packs": [valid, valid]]),
            .success(["packs": [negative]]), .success(["packs": [badTitle]])
        ])
        let store = makeStore(client)
        await store.refresh()
        let original = store.packs
        XCTAssertEqual(original.count, 1)
        for _ in 0..<3 {
            await store.refresh()
            XCTAssertEqual(store.packs, original)
            XCTAssertNotNil(store.errorMessage)
        }
    }

    func testReportResponseSupportsBoundedUnicodeAndRejectsDuplicateOrFutureReports() async throws {
        let text = String(repeating: "🧬", count: 500)
        let reports: [[String: Any]] = (0..<60).map { index in
            ["id": String(format: "%064x", index), "targetID": "pack", "reason": "confusing", "detail": text,
             "status": "resolved", "version": 1, "resolution": text, "canResolve": true]
        }
        var valid = try packObject(content: validContent()); valid["reports"] = reports
        var duplicate = valid; duplicate["reports"] = [reports[0], reports[0]]
        var futureReport = reports[0]; futureReport["version"] = 2
        var future = valid; future["reports"] = [futureReport]
        let client = PackImmediateClient([.success(["pack": valid]), .success(["pack": duplicate]), .success(["pack": future])])
        let store = makeStore(client)
        await store.open(packID)
        XCTAssertEqual(store.pack?.reports.count, 60)
        for _ in 0..<2 {
            await store.open(packID)
            XCTAssertNil(store.pack)
            XCTAssertNotNil(store.errorMessage)
        }
    }

    func testCanceledPackResponseAndMalformedRequestDoNotPublishOrCallAgain() async throws {
        let started = expectation(description: "Pack read started")
        let client = PackHoldingClient { started.fulfill() }
        let store = makeStore(client)
        let task = Task { await store.open(packID) }
        await fulfillment(of: [started], timeout: 2)
        task.cancel()
        client.complete(try payload(content: validContent()))
        await task.value
        XCTAssertNil(store.pack)
        XCTAssertNil(store.errorMessage)
        XCTAssertFalse(store.isBusy)
        var draft = SharedPackDraft(); draft.content = validContent(); draft.expectedVersion = -1
        let saved = await store.save(draft)
        XCTAssertFalse(saved)
        XCTAssertEqual(client.calls, 1)
    }

    private func makeStore(_ client: SharedLibraryCalling) -> SharedStudyPackStore {
        SharedStudyPackStore(libraryID: libraryID, courseID: "ap-biology", client: client, userID: { "alice" }, observeAuth: false)
    }
    private func validContent() -> SharedPackContent {
        var content = SharedPackContent(); content.title = "Membrane practice"; content.notes = "Compare transport across membranes."
        content.cards = [SharedPackCard(question: "What controls transport?", answer: "The cell membrane.")]
        content.questions = [SharedPackQuestion(prompt: "Which structure regulates entry?", options: ["Membrane", "Sand", "Clock", "Ruler"], correctOptionIndex: 0, explanation: "The membrane is selectively permeable.")]
        return content
    }
    private func packObject(content: SharedPackContent) throws -> [String: Any] {
        ["id": packID, "version": 1, "title": content.title, "content": try content.payload(), "cardCount": content.cards.count,
         "questionCount": content.questions.count, "canEdit": true, "reports": [[String: Any]](), "reportCount": 0, "updatedAt": 1800000000000.0]
    }
    private func payload(content: SharedPackContent) throws -> [String: Any] { ["pack": try packObject(content: content)] }
}

@MainActor private final class PackImmediateClient: SharedLibraryCalling {
    var requests: [(name: String, data: [String: Any])] = []
    var responses: [Result<Any, Error>]
    init(_ responses: [Result<Any, Error>]) { self.responses = responses }
    func call(_ name: String, data: [String: Any]) async throws -> Any {
        requests.append((name, data))
        guard !responses.isEmpty else { throw SharedPackError.invalidResponse }
        return try responses.removeFirst().get()
    }
}

@MainActor private final class PackHoldingClient: SharedLibraryCalling {
    private let started: () -> Void
    private var continuation: CheckedContinuation<Any, Error>?
    private(set) var calls = 0
    init(_ started: @escaping () -> Void) { self.started = started }
    func call(_ name: String, data: [String: Any]) async throws -> Any {
        calls += 1
        return try await withCheckedThrowingContinuation { continuation in self.continuation = continuation; started() }
    }
    func complete(_ value: Any) { continuation?.resume(returning: value); continuation = nil }
}
