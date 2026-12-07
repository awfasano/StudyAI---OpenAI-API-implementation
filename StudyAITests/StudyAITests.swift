import XCTest
import UIKit
import FirebaseFunctions
@testable import StudyAI

@MainActor final class PaywallAccessibilityTests: XCTestCase {
    private func planButton() -> UIButton { PlanOptionButton(type: .system) }

    func testLoadedPlansDoNotKeepTheLoadingDisabledTrait() {
        for selected in [true, false] {
            let button = planButton()
            button.isEnabled = false
            PayWallViewController.updatePlanAccessibility(button, selected: selected)
            button.isEnabled = true

            XCTAssertTrue(button.accessibilityTraits.contains(.button))
            XCTAssertEqual(button.accessibilityTraits.contains(.selected), selected)
            XCTAssertFalse(button.accessibilityTraits.contains(.notEnabled),
                           "A loaded plan must be available to VoiceOver and UI automation.")
            XCTAssertEqual(button.accessibilityValue, selected ? "Selected" : nil)
        }
    }

    func testPlanAvailabilityTracksBillingAndSelectionChanges() {
        let button = planButton()
        PayWallViewController.updatePlanAccessibility(button, selected: true)
        button.isEnabled = false
        XCTAssertTrue(button.accessibilityTraits.contains(.notEnabled))

        PayWallViewController.updatePlanAccessibility(button, selected: false)
        button.isEnabled = true
        XCTAssertFalse(button.accessibilityTraits.contains(.notEnabled))
        XCTAssertFalse(button.accessibilityTraits.contains(.selected))

        PayWallViewController.updatePlanAccessibility(button, selected: true)
        XCTAssertTrue(button.accessibilityTraits.contains(.selected))
        XCTAssertFalse(button.accessibilityTraits.contains(.notEnabled))
        button.isEnabled = false
        XCTAssertTrue(button.accessibilityTraits.contains(.notEnabled))
    }
}

@MainActor final class StudyAIConsentTests: XCTestCase {
    func testPermissionPersistsForOnlyTheAccountAndDisclosureVersion() async throws {
        let suite = "StudyAI.Consent.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var userID: String? = "alice"
        var prompts = 0
        let consent = StudyAIConsent(defaults: defaults, userID: { userID }, prompt: { _ in prompts += 1; return true })
        try await consent.authorize(userID: "alice")
        let restarted = StudyAIConsent(defaults: defaults, userID: { userID }, prompt: { _ in prompts += 1; return true })
        try await restarted.authorize(userID: "alice")
        XCTAssertEqual(prompts, 1)
        userID = "bob"
        try await restarted.authorize(userID: "bob")
        XCTAssertEqual(prompts, 2)
        userID = "alice"
        for key in defaults.persistentDomain(forName: suite)?.keys ?? Dictionary<String, Any>().keys {
            defaults.set(0, forKey: key)
        }
        try await restarted.authorize(userID: "alice")
        XCTAssertEqual(prompts, 3, "An older disclosure must be accepted again")
        restarted.erase(userID: "alice")
        try await restarted.authorize(userID: "alice")
        XCTAssertEqual(prompts, 4)
    }

    func testDeclineAndSignedOutRequestsDoNotRetainPermission() async throws {
        let suite = "StudyAI.Consent.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var userID: String? = "alice"
        var prompts = 0
        let consent = StudyAIConsent(defaults: defaults, userID: { userID }, prompt: { _ in prompts += 1; return false })
        for _ in 0..<2 {
            do { try await consent.authorize(userID: "alice"); XCTFail("Decline must stop authorization") }
            catch { XCTAssertEqual(error as? StudyAIRequestError, .aiPermissionDeclined) }
        }
        userID = nil
        do { try await consent.authorize(userID: "alice"); XCTFail("Signed-out authorization must fail") }
        catch { XCTAssertEqual(error as? StudyAIRequestError, .accountChanged) }
        XCTAssertEqual(prompts, 2)
        XCTAssertTrue(defaults.persistentDomain(forName: suite)?.isEmpty ?? true)
    }

    func testAccountSwitchDuringPermissionCannotAuthorizeEitherAccount() async throws {
        let suite = "StudyAI.Consent.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var userID: String? = "alice"
        let consent = StudyAIConsent(defaults: defaults, userID: { userID }, prompt: { _ in userID = "bob"; return true })
        do { try await consent.authorize(userID: "alice"); XCTFail("A stale prompt cannot grant permission") }
        catch { XCTAssertEqual(error as? StudyAIRequestError, .accountChanged) }
        XCTAssertTrue(defaults.persistentDomain(forName: suite)?.isEmpty ?? true)
    }

    func testConcurrentRequestsShareOnePermissionPrompt() async throws {
        let suite = "StudyAI.Consent.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var response: CheckedContinuation<Bool, Never>?
        var prompts = 0
        let consent = StudyAIConsent(defaults: defaults, userID: { "alice" }, prompt: { _ in
            prompts += 1
            return await withCheckedContinuation { response = $0 }
        })
        let first = Task { try await consent.authorize(userID: "alice") }
        let second = Task { try await consent.authorize(userID: "alice") }
        for _ in 0..<100 where response == nil { await Task.yield() }
        let reply = try XCTUnwrap(response)
        reply.resume(returning: true)
        try await first.value
        try await second.value
        XCTAssertEqual(prompts, 1)
    }

    func testCancelledPermissionCannotBePersisted() async throws {
        let suite = "StudyAI.Consent.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var response: CheckedContinuation<Bool, Never>?
        let consent = StudyAIConsent(defaults: defaults, userID: { "alice" }, prompt: { _ in
            await withCheckedContinuation { response = $0 }
        })
        let pending = Task { try await consent.authorize(userID: "alice") }
        for _ in 0..<100 where response == nil { await Task.yield() }
        pending.cancel()
        try XCTUnwrap(response).resume(returning: true)
        do { try await pending.value; XCTFail("Cancelled requests cannot retain permission") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertTrue(defaults.persistentDomain(forName: suite)?.isEmpty ?? true)
    }

    func testLegacyDeclineNeverCreatesReceiptOrInvokesProvider() async throws {
        let receipts = StudyAIRequestRegistry(memoryOnly: true)
        let finished = expectation(description: "declined")
        let service = _MessageService(userID: { "alice" }, consent: { _ in throw StudyAIRequestError.aiPermissionDeclined },
            call: { _, _, _ in XCTFail("No provider call without consent") }, requests: receipts)
        let payload: [String: Any] = ["message": "Private draft", "max_tokens": 3000]
        service.requestContent(endpoint: "getDataGrammar", data: payload, onAuthorized: { XCTFail("No loading UI before permission") }) { result in
            if case .failure(let error) = result { XCTAssertEqual(error as? StudyAIRequestError, .aiPermissionDeclined) }
            else { XCTFail("Expected decline") }
            finished.fulfill()
        }
        await fulfillment(of: [finished], timeout: 2)
        XCTAssertFalse(try service.hasPendingRequest(endpoint: "getDataGrammar", data: payload))
        try service.startNewRequest(endpoint: "getDataGrammar", data: payload)
        XCTAssertFalse(try service.hasPendingRequest(endpoint: "getDataGrammar", data: payload))
    }

    func testLegacyAccountSwitchAfterConsentNeverCreatesReceiptOrInvokesProvider() async throws {
        var userID: String? = "alice"
        let receipts = StudyAIRequestRegistry(memoryOnly: true)
        let finished = expectation(description: "account changed")
        let service = _MessageService(userID: { userID }, consent: { _ in userID = "bob" },
            call: { _, _, _ in XCTFail("No stale-account provider call") }, requests: receipts)
        let payload: [String: Any] = ["message": "Private draft", "max_tokens": 3000]
        service.requestContent(endpoint: "getDataGrammar", data: payload) { result in
            if case .failure(let error) = result { XCTAssertEqual(error as? StudyAIRequestError, .accountChanged) }
            else { XCTFail("Expected account change") }
            finished.fulfill()
        }
        await fulfillment(of: [finished], timeout: 2)
        var accountPayload = payload; accountPayload["expectedUserID"] = "alice"
        XCTAssertFalse(try receipts.contains(userID: "alice", endpoint: "getDataGrammar", payload: accountPayload))
    }
}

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
                controller.generationMode = .fast
                XCTAssertEqual(controller.generationBudget(), budget)
                controller.generationMode = .deep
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
                controller.generationMode = .fast
                XCTAssertEqual(controller.generationBudget(), budget)
                controller.generationMode = .deep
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
        general.generationMode = .deep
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

    @MainActor
    func testLegacyGenerationModesUseTerraWithoutChangingResponseBudgets() throws {
        let controller = try makeGenerator(subject: "Science", field: "Biology")
        XCTAssertEqual(controller.generationMode, .fast)
        for (mode, budget) in [(MainViewController.GenerationMode.fast, 4_000), (.deep, 8_000)] {
            controller.generationMode = mode
            let payload = LegacyAIRequest.generationPayload(message: "Explain enzymes", system: "Use plain text.", maxTokens: controller.generationBudget())
            XCTAssertEqual(payload["model"] as? String, "gpt-5.6-terra")
            XCTAssertEqual(payload["max_tokens"] as? Int, budget)
            XCTAssertEqual(payload["message"] as? String, "Explain enzymes")
            XCTAssertEqual(payload["system"] as? String, "Use plain text.")
            XCTAssertNoThrow(try LegacyAIRequest.validate(endpoint: "getData", data: payload))
        }
        controller.toggleGPTLevel(self)
        XCTAssertEqual(controller.generationMode, .fast)
        XCTAssertFalse(controller.isViewLoaded)
    }

    func testGrammarExplicitlyUsesTerraAndPreservesLegacyModelValidation() throws {
        let payload = LegacyAIRequest.grammarPayload(message: "The enzymes works.")
        XCTAssertEqual(payload["model"] as? String, "gpt-5.6-terra")
        XCTAssertEqual(payload["max_tokens"] as? Int, 3_000)
        XCTAssertEqual(payload["message"] as? String, "The enzymes works.")
        XCTAssertNoThrow(try LegacyAIRequest.validate(endpoint: "getDataGrammar", data: payload))
        var legacy = payload
        legacy.removeValue(forKey: "model")
        XCTAssertNoThrow(try LegacyAIRequest.validate(endpoint: "getDataGrammar", data: legacy))
        legacy["model"] = "unsupported"
        XCTAssertThrowsError(try LegacyAIRequest.validate(endpoint: "getDataGrammar", data: legacy))
        for model in ["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini", "gpt-5-mini", "gpt-5", "gpt-5.4-mini", "gpt-5.6-terra"] {
            legacy["model"] = model
            XCTAssertNoThrow(try LegacyAIRequest.validate(endpoint: "getDataGrammar", data: legacy))
        }
    }

    func testLegacyRequestRejectsUnsupportedModelsOversizedTextAndInvalidBudgets() throws {
        let valid: [String: Any] = ["message": "Explain photosynthesis", "model": "gpt-4.1-mini", "max_tokens": 2000]
        var upgraded = valid; upgraded["model"] = "gpt-5.4-mini"
        XCTAssertNoThrow(try LegacyAIRequest.validate(endpoint: "getData", data: upgraded))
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
        let service = _MessageService(userID: { "alice" }, consent: { _ in }) { endpoint, payload, completion in
            XCTAssertEqual(endpoint, "getMessages")
            XCTAssertEqual(payload["model"] as? String, "gpt-5.6-terra")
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
        let started = expectation(description: "transport started")
        let finished = expectation(description: "account changed")
        var uid: String? = "alice"
        var reply: ((Result<Any, Error>) -> Void)?
        let service = _MessageService(userID: { uid }, consent: { _ in }) { _, _, completion in reply = completion; started.fulfill() }
        service.sendMessage(messages: [["role": "user", "content": "Question"]]) { result in
            guard case .failure(let error) = result else { XCTFail("Must reject stale account response"); finished.fulfill(); return }
            XCTAssertEqual(error as? StudyAIRequestError, .accountChanged)
            finished.fulfill()
        }
        wait(for: [started], timeout: 1)
        uid = "bob"
        reply?(.success(["info": ["content": "Alice’s answer"]]))
        wait(for: [finished], timeout: 1)
    }

    func testSignedOutLegacyRequestDoesNotInvokeTransport() {
        let finished = expectation(description: "signed out")
        let service = _MessageService(userID: { nil }, consent: { _ in }) { _, _, _ in XCTFail("Signed-out requests must not call the backend") }
        service.sendMessage(messages: [["role": "user", "content": "Question"]]) { result in
            guard case .failure(let error) = result else { XCTFail("Expected sign-in error"); finished.fulfill(); return }
            XCTAssertEqual(error as? StudyAIRequestError, .signInRequired)
            finished.fulfill()
        }
        wait(for: [finished], timeout: 1)
    }

    func testAccessReadFailureCannotGrantFreeAllowance() {
        let finished = expectation(description: "read failure")
        let manager = StudyAccessManager(userID: { "alice" }, call: { name, payload, completion in
            XCTAssertEqual(name, "getStudyAccess")
            XCTAssertEqual(payload["expectedUserID"] as? String, "alice")
            completion(.failure(StudyAccessError.unavailable))
        })
        manager.accessSnapshot(for: .generator) { snapshot in
            XCTAssertFalse(snapshot.canUseFeature)
            XCTAssertEqual(snapshot.remainingFreeUses, 0)
            XCTAssertNotNil(snapshot.errorMessage)
            finished.fulfill()
        }
        wait(for: [finished], timeout: 1)
    }

    func testAccessAndUsageNeverSwitchToNewAccountAfterServerLookup() {
        let finished = expectation(description: "access rejected")
        let recorded = expectation(description: "usage rejected")
        var uid: String? = "alice"
        var callbacks: [(Result<Any, Error>) -> Void] = []
        let manager = StudyAccessManager(userID: { uid }, call: { _, _, completion in callbacks.append(completion) })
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
        callbacks.forEach { $0(.success(serverAccessPayload())) }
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
        XCTAssertTrue(math.contains("studyai-math://renderer/MathJax/tex-chtml.js"))
        XCTAssertFalse(math.contains("cdn.jsdelivr.net"))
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

    func testServerAccessRejectsForgedMalformedAndMismatchedSnapshots() throws {
        let valid = serverAccessPayload()
        let snapshot = try StudyAccessSnapshot.parse(valid, feature: .generator)
        XCTAssertTrue(snapshot.canUseFeature)
        XCTAssertEqual(snapshot.remainingTokens, 90_000)
        XCTAssertNotNil(snapshot.resetAt)
        for (field, invalid) in [("isPremium", 1 as Any), ("remainingTokens", -1 as Any), ("remainingTokens", 100_001 as Any),
                                 ("dailyTokenLimit", true as Any), ("policyVersion", 1 as Any), ("resetAt", Double.nan as Any)] {
            var broken = valid; broken[field] = invalid
            XCTAssertThrowsError(try StudyAccessSnapshot.parse(broken, feature: .generator))
        }
        XCTAssertThrowsError(try StudyAccessSnapshot.parse(valid, feature: .grammar))
        var exhausted = valid; exhausted["remainingTokens"] = 0; exhausted["isPremium"] = true
        let premium = try StudyAccessSnapshot.parse(exhausted, feature: .generator)
        XCTAssertFalse(premium.canUseFeature)
        XCTAssertTrue(premium.limitMessage.contains("daily AI budget"))
        XCTAssertTrue(premium.limitMessage.contains("resets"))
    }

    func testServerUsageRecordingNeverWritesClientCounters() {
        let finished = expectation(description: "compatibility hook")
        let access = StudyAccessManager(userID: { "alice" }, call: { _, _, _ in XCTFail("Server already settled usage; client must not write or request another settlement") })
        access.recordSuccessfulUse(for: .generator, expectedUserID: "alice") { result in
            do { try result.get() } catch { XCTFail("Unexpected accounting error: \(error)") }
            finished.fulfill()
        }
        wait(for: [finished], timeout: 1)
    }

    func testBillingSyncAcceptsMatchingValidatedServerSnapshots() {
        let finished = expectation(description: "verified server result")
        let access = StudyAccessManager(userID: { "alice" }, call: { name, payload, completion in
            XCTAssertEqual(name, "syncStudyBilling")
            XCTAssertEqual(payload["expectedUserID"] as? String, "alice")
            var generator = self.serverAccessPayload(); generator["isPremium"] = true
            var grammar = generator; grammar["feature"] = "grammar"; grammar["dailyLimit"] = 2; grammar["remainingFreeUses"] = 2
            completion(.success(["generator": generator, "grammar": grammar]))
        })
        access.syncBilling { result in XCTAssertEqual(try? result.get().isPremium, true); finished.fulfill() }
        wait(for: [finished], timeout: 1)
    }

    func testBillingSyncRejectsMissingMalformedAndConflictingSnapshots() {
        var generator = serverAccessPayload(); generator["isPremium"] = true
        var grammar = generator; grammar["feature"] = "grammar"; grammar["dailyLimit"] = 2; grammar["remainingFreeUses"] = 2
        var freeGrammar = grammar; freeGrammar["isPremium"] = false
        var malformedGrammar = grammar; malformedGrammar["isPremium"] = 1
        let invalid: [Any] = [
            "unexpected response", [:], ["generator": generator], ["grammar": grammar],
            ["generator": grammar, "grammar": generator],
            ["generator": generator, "grammar": malformedGrammar],
            ["generator": generator, "grammar": freeGrammar]
        ]
        let finished = expectation(description: "invalid billing replies rejected")
        finished.expectedFulfillmentCount = invalid.count
        for payload in invalid {
            let access = StudyAccessManager(userID: { "alice" }, call: { _, _, completion in completion(.success(payload)) })
            access.syncBilling { result in
                if case .failure(let error) = result { XCTAssertTrue(error is StudyAccessError) }
                else { XCTFail("An invalid billing reply must not unlock Premium") }
                finished.fulfill()
            }
        }
        wait(for: [finished], timeout: 1)
    }

    func testBillingSyncRequiresSignInWithoutCallingServer() {
        let finished = expectation(description: "sign-in required")
        finished.expectedFulfillmentCount = 2
        for uid: String? in [nil, ""] {
            let access = StudyAccessManager(userID: { uid }, call: { _, _, _ in XCTFail("Unsigned billing sync must not call the server") })
            access.syncBilling { result in
                if case .failure(let error) = result { XCTAssertEqual(error as? StudyAIRequestError, .signInRequired) }
                else { XCTFail("Unsigned billing sync must fail") }
                finished.fulfill()
            }
        }
        wait(for: [finished], timeout: 1)
    }

    func testBillingSyncPreservesVerificationFailure() {
        let finished = expectation(description: "server verification failure")
        let access = StudyAccessManager(userID: { "alice" }, call: { _, _, completion in
            completion(.failure(NSError(domain: FunctionsErrorDomain, code: FunctionsErrorCode.unavailable.rawValue)))
        })
        access.syncBilling { result in
            if case .failure(let error) = result {
                XCTAssertEqual((error as NSError).domain, FunctionsErrorDomain)
                XCTAssertEqual((error as NSError).code, FunctionsErrorCode.unavailable.rawValue)
            } else { XCTFail("Unverified billing must not unlock Premium") }
            finished.fulfill()
        }
        wait(for: [finished], timeout: 1)
    }

    func testBillingSyncRejectsAccountChangeBeforeServerReply() {
        var uid: String? = "alice"
        var reply: ((Result<Any, Error>) -> Void)?
        let finished = expectation(description: "old account's billing reply ignored")
        let access = StudyAccessManager(userID: { uid }, call: { _, _, completion in reply = completion })
        access.syncBilling { result in
            if case .failure(let error) = result { XCTAssertEqual(error as? StudyAIRequestError, .accountChanged) }
            else { XCTFail("Previous account must not unlock the new account") }
            finished.fulfill()
        }
        uid = "bob"
        var generator = serverAccessPayload(); generator["isPremium"] = true
        var grammar = generator; grammar["feature"] = "grammar"
        reply?(.success(["generator": generator, "grammar": grammar]))
        wait(for: [finished], timeout: 1)
    }

    func testBillingSyncRejectsAccountChangeAfterReplyBeforeDelivery() {
        var uid: String? = "alice"
        let finished = expectation(description: "queued billing callback rechecks account")
        let access = StudyAccessManager(userID: { uid }, call: { _, _, completion in
            var generator = self.serverAccessPayload(); generator["isPremium"] = true
            var grammar = generator; grammar["feature"] = "grammar"; grammar["dailyLimit"] = 2; grammar["remainingFreeUses"] = 2
            completion(.success(["generator": generator, "grammar": grammar]))
            uid = "bob"
        })
        access.syncBilling { result in
            if case .failure(let error) = result { XCTAssertEqual(error as? StudyAIRequestError, .accountChanged) }
            else { XCTFail("Queued Premium state must not cross accounts") }
            finished.fulfill()
        }
        wait(for: [finished], timeout: 1)
    }

    func testRequestReceiptSurvivesRelaunchWithoutSavingSourceText() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = "Private notes that must not be copied into receipt storage"
        let payload: [String: Any] = ["message": source, "model": "gpt-4.1-mini", "max_tokens": 2000]
        let first = try StudyAIRequestRegistry(directory: directory).prepare(userID: "alice", endpoint: "getData", payload: payload)
        let restarted = StudyAIRequestRegistry(directory: directory)
        let retry = try restarted.prepare(userID: "alice", endpoint: "getData", payload: payload)
        XCTAssertEqual(first.identity, retry.identity)
        XCTAssertTrue(retry.isRetry)
        let file = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).first)
        XCTAssertFalse(try String(contentsOf: file).contains(source))
        let otherAccount = try restarted.prepare(userID: "bob", endpoint: "getData", payload: payload)
        XCTAssertNotEqual(otherAccount.identity, first.identity)
        var changed = payload; changed["message"] = source + " edited"
        let edit = try restarted.prepare(userID: "alice", endpoint: "getData", payload: changed)
        XCTAssertNotEqual(edit.identity, first.identity)
        try restarted.complete(retry, userID: "alice")
        XCTAssertNotEqual(try restarted.prepare(userID: "alice", endpoint: "getData", payload: payload).identity, first.identity)
        try restarted.erase(userID: "alice")
        XCTAssertEqual(try StudyAIRequestRegistry(directory: directory).prepare(userID: "bob", endpoint: "getData", payload: payload).identity, otherAccount.identity)
    }

    func testLegacyTransportReusesFailedReceiptAndUsesNewIdentityAfterSuccess() {
        let finished = expectation(description: "three calls")
        var identities: [String] = []
        let service = _MessageService(userID: { "alice" }, consent: { _ in }, call: { _, payload, completion in
            XCTAssertEqual(payload["expectedUserID"] as? String, "alice")
            identities.append(payload["requestID"] as? String ?? "")
            if identities.count == 1 { completion(.failure(NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut))) }
            else { completion(.success(["info": ["content": "Answer"]])) }
        })
        let messages = [["role": "user", "content": "Question"]]
        service.sendMessage(messages: messages) { _ in
            service.sendMessage(messages: messages) { _ in
                service.sendMessage(messages: messages) { _ in
                    XCTAssertEqual(identities[0], identities[1])
                    XCTAssertNotEqual(identities[1], identities[2])
                    finished.fulfill()
                }
            }
        }
        wait(for: [finished], timeout: 1)
    }

    func testLegacyRetryEligibilityRequiresExistingMatchingAccountReceipt() throws {
        var uid: String? = "alice"
        let receipts = StudyAIRequestRegistry(memoryOnly: true)
        let service = _MessageService(userID: { uid }, consent: { _ in }, call: { _, _, _ in XCTFail("Receipt lookup must not contact a service") }, requests: receipts)
        let payload: [String: Any] = ["message": "Correct this sentence.", "max_tokens": 3000]
        XCTAssertFalse(try service.hasPendingRequest(endpoint: "getDataGrammar", data: payload))
        XCTAssertFalse(try service.hasPendingRequest(endpoint: "getDataGrammar", data: payload), "Checking retry eligibility must not create a receipt")
        var owned = payload; owned["expectedUserID"] = "alice"
        let ticket = try receipts.prepare(userID: "alice", endpoint: "getDataGrammar", payload: owned)
        XCTAssertFalse(ticket.isRetry)
        XCTAssertTrue(try service.hasPendingRequest(endpoint: "getDataGrammar", data: payload))
        var edited = payload; edited["message"] = "A different sentence."
        XCTAssertFalse(try service.hasPendingRequest(endpoint: "getDataGrammar", data: edited))
        uid = "bob"
        XCTAssertFalse(try service.hasPendingRequest(endpoint: "getDataGrammar", data: payload))
        uid = "alice"
        try receipts.complete(ticket, userID: "alice")
        XCTAssertFalse(try service.hasPendingRequest(endpoint: "getDataGrammar", data: payload))
    }

    func testExplicitNewRequestAndV2Routing() throws {
        for name in ["getData", "getMessages", "getDataWithImage", "getDataGrammar", "generateStudyPlan"] {
            XCTAssertEqual(StudyAICallableNames.serverName(for: name), name + "V2")
        }
        XCTAssertEqual(StudyAICallableNames.serverName(for: "getStudyAccess"), "getStudyAccess")
        XCTAssertTrue(IAPManager.needsMigrationNotice(wasAnonymous: true, anonymousHadPremium: true, identifiedHasPremium: false))
        XCTAssertFalse(IAPManager.needsMigrationNotice(wasAnonymous: false, anonymousHadPremium: true, identifiedHasPremium: false))
        XCTAssertFalse(IAPManager.needsMigrationNotice(wasAnonymous: true, anonymousHadPremium: true, identifiedHasPremium: true))
    }

    func testRetryErrorMessagesDistinguishPendingExpiredAndDailyBudget() {
        func error(_ reason: String, _ code: FunctionsErrorCode) -> NSError {
            NSError(domain: FunctionsErrorDomain, code: code.rawValue, userInfo: [FunctionsErrorDetailsKey: ["reason": reason, "resetAt": Date().addingTimeInterval(3600).timeIntervalSince1970 * 1000]])
        }
        XCTAssertTrue(StudyAIErrorMessage.message(for: error("request_in_progress", .aborted))?.contains("without starting another") == true)
        XCTAssertTrue(StudyAIErrorMessage.message(for: error("request_expired", .invalidArgument))?.contains("retry window") == true)
        XCTAssertTrue(StudyAIErrorMessage.message(for: error("token_limit", .resourceExhausted))?.contains("Resets") == true)
        XCTAssertEqual(StudyAIErrorMessage.message(for: error("account_changed", .failedPrecondition)), StudyAIRequestError.accountChanged.localizedDescription)
    }

    private func serverAccessPayload() -> [String: Any] {
        ["policyVersion": 2, "feature": "generator", "isPremium": false, "dailyLimit": 3,
         "remainingFreeUses": 2, "resetAt": Date().addingTimeInterval(3600).timeIntervalSince1970 * 1000,
         "remainingTokens": 90_000, "dailyTokenLimit": 100_000]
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

final class AccountDeletionCoordinatorTests: XCTestCase {
    @MainActor
    func testAcceptedDeletionCompletesWhenServerRemovesCurrentUser() async throws {
        let suite = "StudyAI.AccountDeletionTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var userID: String? = "alice"
        var calls = 0
        var wiped: [String] = []
        var signedOut: [String] = []
        var markerExistedBeforeWipe = false
        let coordinator = AccountDeletionCoordinator(
            transport: { requested, timeout in
                XCTAssertEqual(requested, "alice")
                XCTAssertLessThanOrEqual(timeout, 8)
                calls += 1
                if calls == 1 { return AccountDeletionReply(status: .pending, requestID: "request-a") }
                userID = nil
                return AccountDeletionReply(status: .complete, requestID: "request-a")
            },
            localWipe: { owner in
                wiped.append(owner)
                markerExistedBeforeWipe = defaults.object(forKey: "studyai.accountDeletion.accepted.alice") != nil
            },
            currentUserID: { userID },
            signOut: { signedOut.append($0) },
            defaults: defaults, notifications: NotificationCenter(), sleep: { _ in }
        )
        let outcome = try await coordinator.delete(userID: "alice")
        XCTAssertEqual(outcome.status, .complete)
        XCTAssertNil(outcome.localCleanupError)
        XCTAssertEqual(calls, 2)
        XCTAssertTrue(markerExistedBeforeWipe)
        XCTAssertFalse(wiped.isEmpty)
        XCTAssertTrue(wiped.allSatisfy { $0 == "alice" })
        XCTAssertEqual(signedOut, ["alice"])
        XCTAssertTrue(coordinator.isDeletionPending(userID: "alice"))
        XCTAssertFalse(coordinator.isRunning(userID: "alice"))
    }

    @MainActor
    func testLateAcceptanceNeverSignsOutDifferentAccount() async throws {
        let suite = "StudyAI.AccountDeletionTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var userID: String? = "alice"
        var wiped: [String] = []
        var signedOut: [String] = []
        let coordinator = AccountDeletionCoordinator(
            transport: { _, _ in
                userID = "bob"
                return AccountDeletionReply(status: .complete, requestID: "request-a")
            },
            localWipe: { wiped.append($0) }, currentUserID: { userID },
            signOut: { signedOut.append($0) }, defaults: defaults,
            notifications: NotificationCenter(), sleep: { _ in }
        )
        let outcome = try await coordinator.delete(userID: "alice")
        XCTAssertEqual(outcome.userID, "alice")
        XCTAssertEqual(userID, "bob")
        XCTAssertTrue(signedOut.isEmpty)
        XCTAssertTrue(wiped.allSatisfy { $0 == "alice" })
        XCTAssertTrue(coordinator.isDeletionPending(userID: "alice"))
        XCTAssertFalse(coordinator.isDeletionPending(userID: "bob"))
    }

    @MainActor
    func testPendingDeletionSurvivesTransportAndLocalCleanupFailures() async throws {
        let suite = "StudyAI.AccountDeletionTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data([1]), forKey: "studyai.registration.pending.alice")
        defaults.set(Data([2]), forKey: "studyai.registration.pending.bob")
        var calls = 0
        var shouldFailCleanup = true
        var signedOut = false
        let coordinator = AccountDeletionCoordinator(
            transport: { _, _ in
                calls += 1
                if calls == 1 { return AccountDeletionReply(status: .pending, requestID: "request-a") }
                throw AccountDeletionError.timedOut
            },
            localWipe: { _ in
                if shouldFailCleanup { throw CocoaError(.fileWriteNoPermission) }
            }, currentUserID: { "alice" }, signOut: { _ in signedOut = true },
            defaults: defaults, notifications: NotificationCenter(), sleep: { _ in }
        )
        let outcome = try await coordinator.delete(userID: "alice")
        XCTAssertEqual(outcome.status, .pending)
        XCTAssertNotNil(outcome.localCleanupError)
        XCTAssertTrue(signedOut)
        XCTAssertTrue(coordinator.isDeletionPending(userID: "alice"))
        XCTAssertNil(defaults.object(forKey: "studyai.registration.pending.alice"))
        XCTAssertNotNil(defaults.object(forKey: "studyai.registration.pending.bob"))
        shouldFailCleanup = false
        XCTAssertNoThrow(try coordinator.erasePendingLocalData(userID: "alice"))
    }

    @MainActor
    func testRejectedDeletionDoesNotEraseFilesOrSignOut() async throws {
        let suite = "StudyAI.AccountDeletionTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var wiped = false
        var signedOut = false
        let coordinator = AccountDeletionCoordinator(
            transport: { _, _ in throw NSError(domain: "com.firebase.functions", code: 7) },
            localWipe: { _ in wiped = true }, currentUserID: { "alice" },
            signOut: { _ in signedOut = true }, defaults: defaults,
            notifications: NotificationCenter(), sleep: { _ in }
        )
        do {
            _ = try await coordinator.delete(userID: "alice")
            XCTFail("A rejected request must remain an error.")
        } catch {
            XCTAssertFalse(wiped)
            XCTAssertFalse(signedOut)
            XCTAssertFalse(coordinator.isDeletionPending(userID: "alice"))
            XCTAssertFalse(coordinator.isRunning(userID: "alice"))
        }
        for payload: [String: Any] in [["status": "complete"], ["status": "pending", "requestID": " "], ["status": "unknown", "requestID": "request-a"]] {
            XCTAssertThrowsError(try AccountDeletionReply(data: payload))
        }
    }
}

extension AccountDeletionCoordinatorTests {
    @MainActor
    func testUnconfirmedDeletionSurvivesRelaunchAndReconcilesLateAcceptance() async throws {
        let suite = "StudyAI.AccountDeletionTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var currentUserID: String? = "alice"
        var wiped: [String] = []
        var signedOut: [String] = []
        var persistedBeforeDispatch = false
        let coordinator = AccountDeletionCoordinator(
            transport: { _, _ in
                persistedBeforeDispatch = defaults.string(forKey: "studyai.accountDeletion.submitted.alice") != nil
                throw AccountDeletionError.timedOut
            }, localWipe: { wiped.append($0) }, currentUserID: { currentUserID },
            signOut: { signedOut.append($0) }, defaults: defaults,
            notifications: NotificationCenter(), sleep: { _ in }
        )
        let outcome = try await coordinator.delete(userID: "alice")
        XCTAssertTrue(persistedBeforeDispatch)
        XCTAssertFalse(outcome.serverConfirmed)
        XCTAssertTrue(outcome.message.contains("could not confirm server deletion"))
        XCTAssertEqual(outcome.status, .pending)
        XCTAssertEqual(signedOut, ["alice"])
        let relaunched = AccountDeletionCoordinator(
            transport: { _, _ in throw AccountDeletionError.timedOut },
            localWipe: { wiped.append($0) }, currentUserID: { currentUserID },
            signOut: { signedOut.append($0) }, defaults: defaults,
            notifications: NotificationCenter(), sleep: { _ in }
        )
        XCTAssertTrue(relaunched.isDeletionPending(userID: "alice"))
        XCTAssertFalse(relaunched.isDeletionServerConfirmed(userID: "alice"))
        currentUserID = "bob"
        await relaunched.reconcileAcceptedResponse(AccountDeletionReply(status: .pending, requestID: "server-request"), userID: "alice")
        XCTAssertTrue(relaunched.isDeletionServerConfirmed(userID: "alice"))
        XCTAssertEqual(relaunched.lastOutcome?.requestID, "server-request")
        XCTAssertEqual(signedOut, ["alice"])
        XCTAssertTrue(wiped.allSatisfy { $0 == "alice" })
        XCTAssertFalse(relaunched.isDeletionPending(userID: "bob"))
    }

    @MainActor
    func testDeletionPollingStopsAtBoundAndPreservesServerContract() async throws {
        let suite = "StudyAI.AccountDeletionTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let reply = try AccountDeletionReply(data: ["status": "pending", "requestID": "server-request"])
        var calls = 0
        let coordinator = AccountDeletionCoordinator(
            transport: { _, _ in calls += 1; return reply },
            localWipe: { _ in }, currentUserID: { "alice" }, signOut: { _ in },
            defaults: defaults, notifications: NotificationCenter(), now: { 0 },
            sleep: { _ in }, maximumDuration: 15, maximumAttempts: 4
        )
        let outcome = try await coordinator.delete(userID: "alice")
        XCTAssertEqual(calls, 4)
        XCTAssertEqual(outcome.status, .pending)
        XCTAssertTrue(outcome.serverConfirmed)
        XCTAssertTrue(outcome.message.contains("can take several minutes"))
        XCTAssertTrue(outcome.message.contains("does not cancel an App Store subscription"))
        XCTAssertFalse(coordinator.isRunning(userID: "alice"))
    }
}

extension AccountDeletionCoordinatorTests {
    @MainActor
    func testRejectedRetryPreservesEarlierUnconfirmedSubmission() async throws {
        let suite = "StudyAI.AccountDeletionTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("earlier-attempt", forKey: "studyai.accountDeletion.submitted.alice")
        let coordinator = AccountDeletionCoordinator(
            transport: { _, _ in throw NSError(domain: "com.firebase.functions", code: 16) },
            localWipe: { _ in }, currentUserID: { "alice" }, signOut: { _ in },
            defaults: defaults, notifications: NotificationCenter(), sleep: { _ in }
        )
        let outcome = try await coordinator.delete(userID: "alice")
        XCTAssertFalse(outcome.serverConfirmed)
        XCTAssertTrue(coordinator.isDeletionPending(userID: "alice"))
        XCTAssertEqual(defaults.string(forKey: "studyai.accountDeletion.submitted.alice"), "earlier-attempt")
    }

    @MainActor
    func testCacheWipeSuspensionCannotSignOutNewAccount() async throws {
        let suite = "StudyAI.AccountDeletionTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var userID: String? = "alice"
        var cacheWipes = 0
        var signedOut = false
        let coordinator = AccountDeletionCoordinator(
            transport: { _, _ in AccountDeletionReply(status: .pending, requestID: "server-request") },
            localWipe: { _ in },
            cacheWipe: { owner in
                XCTAssertEqual(owner, "alice")
                cacheWipes += 1
                userID = "bob"
                throw CocoaError(.fileWriteNoPermission)
            },
            currentUserID: { userID }, signOut: { _ in signedOut = true },
            defaults: defaults, notifications: NotificationCenter(), sleep: { _ in }, maximumAttempts: 1
        )
        let outcome = try await coordinator.delete(userID: "alice")
        XCTAssertEqual(cacheWipes, 1)
        XCTAssertFalse(signedOut)
        XCTAssertEqual(userID, "bob")
        XCTAssertNotNil(outcome.localCleanupError)
    }
}
