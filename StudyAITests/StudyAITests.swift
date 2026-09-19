import XCTest
import UIKit
@testable import StudyAI

final class StudyAITests: XCTestCase {
    func testStudyResponseAcceptsContentWithoutOptionalTokenMetadata() throws {
        let content = try StudyAIResponse.content(from: ["info": ["content": "  A useful explanation.\n\nAn example.  "]])
        XCTAssertEqual(content, "A useful explanation.\n\nAn example.")
    }

    func testStudyResponseRejectsMalformedAndEmptyPayloads() {
        let invalidPayloads: [Any?] = [
            nil, "unexpected response", [:], ["info": "wrong type"],
            ["info": ["content": 42]], ["info": ["content": " \n\t"]]
        ]
        for payload in invalidPayloads {
            XCTAssertThrowsError(try StudyAIResponse.content(from: payload)) { error in
                XCTAssertTrue(error is StudyAIRequestError)
            }
        }
    }

    func testUserProfileRoundTripPreservesIdentityAndAccountFields() {
        var user = User(id: "test-user", firstName: "Ada", lastName: "Lovelace", email: "ada@example.com", isVerified: true, receivedTokens: true)
        user.isVerifiable = true
        user.tokensRemaining = 123
        let restored = User(data: User.modelToData(user: user))
        XCTAssertEqual(restored.id, user.id)
        XCTAssertEqual(restored.email, user.email)
        XCTAssertEqual(restored.firstName, user.firstName)
        XCTAssertEqual(restored.lastName, user.lastName)
        XCTAssertEqual(restored.isVerified, user.isVerified)
        XCTAssertEqual(restored.isVerifiable, user.isVerifiable)
        XCTAssertEqual(restored.receivedTokens, user.receivedTokens)
        XCTAssertEqual(restored.tokensRemaining, user.tokensRemaining)
    }

    func testLegacyUserIDIsStillReadable() {
        XCTAssertEqual(User(data: ["id": "legacy-user"]).id, "legacy-user")
        XCTAssertEqual(User(data: ["uid": "current-user", "id": "old-user"]).id, "current-user")
    }

    func testHistoryTimestampTakesPrecedenceOverDisplayDate() {
        let record = docInfo(data: ["createdAt": 1_700_000_000.0, "date": "unparseable display value"], key: "saved", subjecID: "Math")
        XCTAssertEqual(record.date, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(record.subject, "Math")
    }

    func testLegacyHistoryDatesRemainReadable() {
        let legacy = docInfo(data: ["date": "2023-04-14 09:30 AM"], key: "legacy", subjecID: "Science")
        XCTAssertNotEqual(legacy.date, .distantPast)
        let iso = docInfo(data: ["date": "2023-04-14T09:30:00Z"], key: "iso", subjecID: "Science")
        XCTAssertEqual(iso.date, ISO8601DateFormatter().date(from: "2023-04-14T09:30:00Z"))
    }

    func testBrokenHistoryDatesDoNotAppearAsNewDocuments() {
        let record = docInfo(data: ["date": "broken"], key: "saved", subjecID: "Math")
        XCTAssertEqual(record.date, .distantPast)
    }

    @MainActor
    func testGeneralGeneratorsOfferLongerMultipleChoiceFormatsWithBoundedBudgets() throws {
        let selections = [("Math", "Calculus"), ("Science", "Physics"), ("Science", "Biology"),
                          ("History", "U.S. History"), ("Social Sciences", "Psychology"),
                          ("English", "Literature"), ("Foreign Languages", "Spanish")]
        for (subject, field) in selections {
            let controller = try makeGenerator(subject: subject, field: field)
            for (count, word, budget) in [(10, "ten", 4_000), (15, "fifteen", 6_000), (20, "twenty", 8_000)] {
                try selectFormat("\(count) Multiple Choice", in: controller)
                let prompt = try XCTUnwrap(controller.typeOfQuestion?.first)
                XCTAssertTrue(prompt.contains(word), "\(subject) / \(field): \(prompt)")
                XCTAssertTrue(prompt.contains("multiple choice questions"))
                XCTAssertEqual(prompt.contains("MathJax"), subject == "Math" || field == "Physics")
                controller.gptType = "gpt-4o-mini"
                XCTAssertEqual(controller.generationBudget(), budget)
                controller.gptType = "gpt-4o"
                XCTAssertEqual(controller.generationBudget(), 8_000)
            }
            XCTAssertFalse(controller.isViewLoaded)
        }
    }

    @MainActor
    func testAPGeneratorsDefaultToTenAndKeepSelectedRecallCount() throws {
        for course in APStudyCatalog.courses {
            let controller = try makeGenerator(subject: course.subject, field: course.field, course: course)
            XCTAssertEqual(controller.keys.first, "10 Recall Questions")
            XCTAssertEqual(controller.questionTypesForDatabse, "10 Recall Questions")
            XCTAssertEqual(controller.typeOfQuestion, controller.useDictionary["10 Recall Questions"])
            for (count, word, budget) in [(10, "ten", 4_000), (15, "fifteen", 6_000), (20, "twenty", 8_000)] {
                try selectFormat("\(count) Recall Questions", in: controller)
                let prompt = try XCTUnwrap(controller.typeOfQuestion?.first)
                XCTAssertTrue(prompt.hasPrefix("Write \(word) original retrieval questions"))
                XCTAssertTrue(prompt.contains("separate answer section with brief reasoning"))
                XCTAssertEqual(controller.questionTypesForDatabse, "\(count) Recall Questions")
                controller.gptType = "gpt-4o-mini"
                XCTAssertEqual(controller.generationBudget(), budget)
                controller.gptType = "gpt-4o"
                XCTAssertEqual(controller.generationBudget(), 8_000)
            }
            XCTAssertFalse(controller.isViewLoaded)
        }
    }

    @MainActor
    func testExistingGeneratorFormatsAndOrdinaryBudgetsRemainAvailable() throws {
        let general = try makeGenerator(subject: "Science", field: "Biology")
        XCTAssertEqual(general.questionTypesForDatabse, "Explain Concept")
        XCTAssertEqual(general.generationBudget(), 4_000)
        try selectFormat("5 Multiple Choice", in: general)
        XCTAssertEqual(general.typeOfQuestion, ["Write five multiple choice questions about "])
        try selectFormat("10 Multiple Choice", in: general)
        XCTAssertEqual(general.typeOfQuestion, ["Create ten multiple choice questions that shows answers at the very bottom"])
        try selectFormat("5 Flashcards", in: general)
        XCTAssertEqual(general.typeOfQuestion, ["Write five flashcards about "])
        try selectFormat("Explain Concept", in: general)
        XCTAssertEqual(general.generationBudget(), 4_000)
        general.gptType = "gpt-4o"
        XCTAssertEqual(general.generationBudget(), 8_000)

        let course = APStudyCatalog.biology
        let ap = try makeGenerator(subject: course.subject, field: course.field, course: course)
        try selectFormat("Recall Practice", in: ap)
        XCTAssertTrue(try XCTUnwrap(ap.typeOfQuestion?.first).hasPrefix("Write five original retrieval questions"))
        try selectFormat("Free-response Practice", in: ap)
        XCTAssertTrue(try XCTUnwrap(ap.typeOfQuestion?.first).hasPrefix("Write two original short free-response"))
        try selectFormat("Explain Concept", in: ap)
        XCTAssertEqual(ap.generationBudget(), 4_000)
    }

    func testLegacyRequestRejectsUnsupportedModelsOversizedTextAndInvalidBudgets() throws {
        let valid: [String: Any] = ["message": "Explain photosynthesis", "model": "gpt-4.1-mini", "max_tokens": 2000]
        XCTAssertNoThrow(try LegacyAIRequest.validate(endpoint: "getData", data: valid))
        for (key, value) in [("model", "gpt-4" as Any), ("message", String(repeating: "é", count: 64_001) as Any),
                             ("max_tokens", true as Any), ("max_tokens", 1.5 as Any), ("max_tokens", 12_001 as Any)] {
            var request = valid
            request[key] = value
            XCTAssertThrowsError(try LegacyAIRequest.validate(endpoint: "getData", data: request))
        }
        var combined = valid
        combined["message"] = String(repeating: "x", count: 64_001)
        combined["system"] = String(repeating: "x", count: 64_001)
        XCTAssertThrowsError(try LegacyAIRequest.validate(endpoint: "getData", data: combined))
        XCTAssertThrowsError(try LegacyAIRequest.validate(endpoint: "otherEndpoint", data: valid))
    }

    func testLegacyMessageRequestRequiresBoundedTextConversation() {
        let valid: [String: Any] = ["messages": [["role": "user", "content": "Hello"]], "model": "gpt-4.1-mini", "max_tokens": 2000]
        XCTAssertNoThrow(try LegacyAIRequest.validate(endpoint: "getMessages", data: valid))
        for messages in [[], [["role": "tool", "content": "Hello"]], [["role": "user", "content": " "]],
                         Array(repeating: ["role": "user", "content": "Hello"], count: 25)] {
            var data = valid
            data["messages"] = messages
            XCTAssertThrowsError(try LegacyAIRequest.validate(endpoint: "getMessages", data: data))
        }
    }

    func testStudyResponseRejectsOversizedAndNullContent() {
        for content in [String(repeating: "x", count: 256_001), "answer\0<script>"] {
            XCTAssertThrowsError(try StudyAIResponse.content(from: ["info": ["content": content]]))
        }
    }

    func testLegacyMessageCompletionIsOnceAndOnMainQueue() {
        let finished = expectation(description: "one completion")
        finished.assertForOverFulfill = true
        var calls = 0
        let service = _MessageService(userID: { "alice" }) { endpoint, payload, completion in
            XCTAssertEqual(endpoint, "getMessages")
            XCTAssertEqual(payload["model"] as? String, "gpt-4.1-mini")
            completion(.success(["info": ["content": "Answer"]]))
            completion(.failure(StudyAIRequestError.emptyResponse))
        }
        service.sendMessage(messages: [["role": "user", "content": "Question"]]) { result in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertEqual(try? result.get(), "Answer")
            calls += 1
            finished.fulfill()
        }
        wait(for: [finished], timeout: 1)
        XCTAssertEqual(calls, 1)
    }

    func testLegacyMessageRejectsResponseAfterAccountChange() {
        let finished = expectation(description: "account changed")
        var uid: String? = "alice"
        var reply: ((Result<Any, Error>) -> Void)?
        let service = _MessageService(userID: { uid }) { _, _, completion in reply = completion }
        service.sendMessage(messages: [["role": "user", "content": "Question"]]) { result in
            guard case .failure(let error) = result else { XCTFail("Must reject stale account response"); finished.fulfill(); return }
            XCTAssertEqual(error as? StudyAIRequestError, .accountChanged)
            finished.fulfill()
        }
        uid = "bob"
        reply?(.success(["info": ["content": "Alice’s answer"]]))
        wait(for: [finished], timeout: 1)
    }

    func testSignedOutLegacyRequestDoesNotInvokeTransport() {
        let finished = expectation(description: "signed out")
        let service = _MessageService(userID: { nil }) { _, _, _ in XCTFail("Signed-out requests must not call the backend") }
        service.sendMessage(messages: [["role": "user", "content": "Question"]]) { result in
            guard case .failure(let error) = result else { XCTFail("Expected sign-in error"); finished.fulfill(); return }
            XCTAssertEqual(error as? StudyAIRequestError, .signInRequired)
            finished.fulfill()
        }
        wait(for: [finished], timeout: 1)
    }

    func testAccessReadFailureCannotGrantFreeAllowance() {
        let finished = expectation(description: "read failure")
        let manager = StudyAccessManager(userID: { "alice" }, premium: { $0(.success(false)) },
                                        readUsage: { _, completion in completion(.failure(StudyAccessError.unavailable)) })
        manager.accessSnapshot(for: .generator) { snapshot in
            XCTAssertFalse(snapshot.canUseFeature)
            XCTAssertEqual(snapshot.remainingFreeUses, 0)
            XCTAssertNotNil(snapshot.errorMessage)
            finished.fulfill()
        }
        wait(for: [finished], timeout: 1)
    }

    func testAccessAndUsageNeverSwitchToNewAccountAfterPremiumLookup() {
        let finished = expectation(description: "access rejected")
        let recorded = expectation(description: "usage rejected")
        var uid: String? = "alice"
        var callbacks: [(Result<Bool, Error>) -> Void] = []
        let manager = StudyAccessManager(userID: { uid }, premium: { callbacks.append($0) },
                                        readUsage: { _, _ in XCTFail("No read for changed account") },
                                        updateUsage: { _, _, _, _ in XCTFail("No write for changed account") })
        manager.accessSnapshot(for: .generator) { snapshot in
            XCTAssertFalse(snapshot.canUseFeature)
            XCTAssertNotNil(snapshot.errorMessage)
            finished.fulfill()
        }
        manager.recordSuccessfulUse(for: .grammar, expectedUserID: "alice") { result in
            guard case .failure(let error) = result else { XCTFail("Must reject usage"); recorded.fulfill(); return }
            XCTAssertEqual(error as? StudyAIRequestError, .accountChanged)
            recorded.fulfill()
        }
        uid = "bob"
        callbacks.forEach { $0(.success(false)) }
        wait(for: [finished, recorded], timeout: 1)
    }

    func testUsagePolicyRolloverPreservesCountsAndRejectsCorruptCounters() throws {
        let today = "2026-09-19"
        let field = StudyAccessFeature.generator.counterField
        let grammar = StudyAccessFeature.grammar.counterField
        let rolled = try StudyUsagePolicy.update(in: ["dailyUsageDate": "2026-09-18", field: 3, grammar: 2], feature: .generator, today: today)
        XCTAssertEqual(rolled[field] as? Int, 1)
        XCTAssertEqual(rolled[grammar] as? Int, 0)
        let sameDay = try StudyUsagePolicy.update(in: ["dailyUsageDate": today, field: 1, grammar: 2], feature: .generator, today: today)
        XCTAssertEqual(sameDay[field] as? Int, 2)
        XCTAssertNil(sameDay[grammar])
        let saturated = try StudyUsagePolicy.update(in: ["dailyUsageDate": today, field: Int.max], feature: .generator, today: today)
        XCTAssertEqual(saturated[field] as? Int, StudyAccessFeature.generator.dailyFreeLimit)
        for badValue in [-1, true, 1.5, "1"] as [Any] {
            XCTAssertThrowsError(try StudyUsagePolicy.count(in: ["dailyUsageDate": today, field: badValue], feature: .generator, today: today))
        }
        XCTAssertThrowsError(try StudyUsagePolicy.count(in: ["dailyUsageDate": 123, field: 1], feature: .generator, today: today))
        XCTAssertThrowsError(try StudyUsagePolicy.count(in: ["dailyUsageDate": "bad-date", field: 1], feature: .generator, today: today))
    }

    func testLegacyHistoryValidationBoundsPathsAndPayload() {
        XCTAssertTrue(LegacyHistoryValidation.isDocumentID("Social Sciences"))
        XCTAssertFalse(LegacyHistoryValidation.isDocumentID("bad/path"))
        XCTAssertFalse(LegacyHistoryValidation.isDocumentID(".."))
        XCTAssertFalse(LegacyHistoryValidation.isDocumentID("__reserved__"))
        XCTAssertTrue(LegacyHistoryValidation.isFieldName("old.record.id"))
        XCTAssertTrue(LegacyHistoryValidation.isValid(subject: "Science", field: "Biology", text: "Answer", question: "Question", docType: "txt", questionType: "Explain", questionTopic: "Cells"))
        XCTAssertFalse(LegacyHistoryValidation.isValid(subject: "Science", field: "Biology", text: String(repeating: "x", count: 256_001), question: "Question", docType: "txt", questionType: "Explain", questionTopic: "Cells"))
    }

    func testPremiumIdentityRequiresBothAuthAndBillingCustomerToMatch() {
        XCTAssertTrue(IAPManager.identityMatches(requested: "alice", authenticated: "alice", customer: "alice"))
        XCTAssertFalse(IAPManager.identityMatches(requested: "alice", authenticated: "bob", customer: "alice"))
        XCTAssertFalse(IAPManager.identityMatches(requested: "alice", authenticated: "alice", customer: "$RCAnonymousID:old"))
        XCTAssertFalse(IAPManager.identityMatches(requested: "alice", authenticated: nil, customer: "alice"))
        XCTAssertFalse(IAPManager.identityMatches(requested: "", authenticated: "", customer: ""))
    }

    func testStudyRendererRemovesScriptsAttributesAndRemoteResources() {
        let attack = "<P onclick='steal()'>Hello <b>world</b></P><script>bad()</script><iframe src='https://example.com'>hidden</iframe><img src=x onerror='steal()'><a href='javascript:bad()'>Answer</a>"
        XCTAssertEqual(StudyContentRenderer.sanitizedFragment(attack), "<p>Hello <b>world</b></p>Answer")
        XCTAssertEqual(StudyContentRenderer.escapedText("<img>&"), "&lt;img&gt;&amp;")
        let document = StudyContentRenderer.htmlDocument(content: attack, format: .html)
        XCTAssertTrue(document.contains("script-src 'none'"))
        XCTAssertTrue(document.contains("connect-src 'none'"))
        XCTAssertFalse(document.contains("<script"))
        XCTAssertFalse(document.contains("onclick"))
        XCTAssertFalse(document.contains("https://example.com"))
        XCTAssertEqual(StudyContentRenderer.sanitizedFragment("<p>Use x < y and z > 0.</p>"), "<p>Use x &lt; y and z &gt; 0.</p>")
        XCTAssertEqual(StudyContentRenderer.sanitizedFragment("<embed src=x><p>Question</p>"), "<p>Question</p>")
    }

    func testStudyRendererEscapesFormulaAndExpandsPrintedAnswers() {
        let math = StudyContentRenderer.htmlDocument(content: "</div><img src=x> $x < y$", format: .formulaText)
        XCTAssertTrue(math.contains("&lt;/div&gt;&lt;img src=x&gt; $x &lt; y$"))
        XCTAssertTrue(math.contains("mathjax@3.2.2/es5/tex-chtml.js"))
        XCTAssertFalse(math.contains("mathjax@3/es5"))
        XCTAssertFalse(math.contains("<img src=x>"))
        let cards = "<details><summary>Question</summary><p>Answer</p></details>"
        XCTAssertEqual(StudyContentRenderer.sanitizedFragment(cards, expandDetails: true), "<section><h3>Question</h3><p>Answer</p></section>")
        XCTAssertTrue(StudyContentRenderer.htmlDocument(content: cards, format: .html, forPrint: true).contains("<section><h3>Question</h3><p>Answer</p></section>"))
    }

    func testStudyRendererAllowsOnlyItsInitialMainDocumentNavigation() {
        XCTAssertTrue(StudyContentRenderer.allowsNavigation(to: URL(string: "about:blank"), isMainFrame: true, isInitialLoad: true))
        XCTAssertFalse(StudyContentRenderer.allowsNavigation(to: URL(string: "about:blank"), isMainFrame: true, isInitialLoad: false))
        XCTAssertFalse(StudyContentRenderer.allowsNavigation(to: URL(string: "about:blank"), isMainFrame: false, isInitialLoad: true))
        for url in ["https://example.com", "file:///private/data", "data:text/html,Hello", "javascript:alert(1)"] {
            XCTAssertFalse(StudyContentRenderer.allowsNavigation(to: URL(string: url), isMainFrame: true, isInitialLoad: true))
        }
    }

    @MainActor
    private func makeGenerator(subject: String, field: String, course: APStudyCourse? = nil) throws -> MainViewController {
        let storyboard = UIStoryboard(name: "Main", bundle: Bundle(for: MainViewController.self))
        let controller = try XCTUnwrap(storyboard.instantiateViewController(withIdentifier: "generatorVC") as? MainViewController)
        controller.subject = subject
        controller.field = field
        controller.apCourse = course
        XCTAssertTrue(controller.configureGenerationFormats())
        XCTAssertFalse(controller.isViewLoaded)
        return controller
    }

    @MainActor
    private func selectFormat(_ title: String, in controller: MainViewController) throws {
        let index = try XCTUnwrap(controller.keys.firstIndex(of: title))
        let picker = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
        controller.collectionView(picker, didSelectItemAt: IndexPath(item: index, section: 0))
        XCTAssertEqual(picker.accessibilityValue, title)
    }
}
