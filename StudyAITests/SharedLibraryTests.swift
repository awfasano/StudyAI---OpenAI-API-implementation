import XCTest
import FirebaseFunctions
@testable import StudyAI

@MainActor
final class SharedLibraryTests: XCTestCase {
    private let libraryID = "0123456789abcdef0123456789abcdef"
    private let otherLibraryID = "abcdef0123456789abcdef0123456789"
    private let uppercaseUUID = "6F04F7AD-55C1-4AB0-8172-B94E6A20DA31"

    func testCreateUsesCallableContractAndNormalizesRetryID() async {
        let client = ImmediateLibraryClient(responses: [["library": libraryPayload()]])
        let store = SharedLibraryStore(client: client, userID: { "student-a" }, observeAuth: false)

        let created = await store.create(title: "Biology friends", courseID: "ap-biology", requestID: uppercaseUUID)

        XCTAssertTrue(created)
        XCTAssertEqual(client.requests.count, 1)
        XCTAssertEqual(client.requests.first?.name, "sharedLibraryCreate")
        XCTAssertEqual(client.requests.first?.data["title"] as? String, "Biology friends")
        XCTAssertEqual(client.requests.first?.data["courseID"] as? String, "ap-biology")
        XCTAssertEqual(client.requests.first?.data["requestID"] as? String, uppercaseUUID.lowercased())
        XCTAssertEqual(store.libraries.map(\.id), [libraryID])
        XCTAssertFalse(store.isBusy)
        XCTAssertNil(store.errorMessage)
    }

    func testJoinNormalizesPastedCodeAndReplacesExistingLibraryWithoutDuplicates() async {
        let client = ImmediateLibraryClient(responses: [
            ["libraries": [libraryPayload(memberCount: 1)]],
            ["library": libraryPayload(memberCount: 2)]
        ])
        let store = SharedLibraryStore(client: client, userID: { "student-a" }, observeAuth: false)
        await store.refresh()

        let joined = await store.join(code: "  a1b2-c3d4-e5f6-1234-abcd\n")

        XCTAssertTrue(joined)
        XCTAssertEqual(client.requests.last?.name, "sharedLibraryJoin")
        // Group separators remain readable; the server accepts and removes them.
        XCTAssertEqual(client.requests.last?.data["inviteCode"] as? String, "A1B2-C3D4-E5F6-1234-ABCD")
        XCTAssertEqual(store.libraries.count, 1)
        XCTAssertEqual(store.libraries.first?.memberCount, 2)
    }

    func testSaveAcceptsServerNormalizedCardIDAndReloadsAuthoritativeLibrary() async {
        let normalizedCardID = uppercaseUUID.lowercased()
        let card = cardPayload(id: normalizedCardID)
        let client = ImmediateLibraryClient(responses: [
            ["card": card],
            ["library": libraryPayload(cardCount: 1), "cards": [card]]
        ])
        let store = SharedLibraryStore(client: client, userID: { "student-a" }, observeAuth: false)

        let saved = await store.saveCard(libraryID: libraryID, cardID: uppercaseUUID,
                                         question: "Why use a control?", answer: "To make a comparison.", unit: "Unit 3")

        XCTAssertTrue(saved)
        XCTAssertEqual(client.requests.map(\.name), ["sharedLibrarySaveCard", "sharedLibraryGet"])
        XCTAssertEqual(client.requests.first?.data["cardID"] as? String, normalizedCardID)
        XCTAssertEqual(client.requests.first?.data["libraryID"] as? String, libraryID)
        XCTAssertEqual(store.cards.map(\.id), [normalizedCardID])
        XCTAssertEqual(store.library?.cardCount, 1)
        XCTAssertNil(store.errorMessage)
    }

    func testDeleteCardUsesCorrectEndpointThenLoadsAuthoritativeCards() async {
        let deletedID = uppercaseUUID.lowercased()
        let classmateCardID = "10c1e292-8040-4340-a010-5782d3a1a715"
        let client = ImmediateLibraryClient(responses: [
            ["library": libraryPayload(cardCount: 1), "cards": [cardPayload(id: deletedID)]],
            ["deleted": true],
            // A classmate added a different card while this request was running.
            ["library": libraryPayload(cardCount: 1), "cards": [cardPayload(id: classmateCardID)]]
        ])
        let store = SharedLibraryStore(client: client, userID: { "student-a" }, observeAuth: false)
        await store.open(libraryID)

        let deleted = await store.deleteCard(libraryID: libraryID, cardID: deletedID)

        XCTAssertTrue(deleted)
        XCTAssertEqual(client.requests.map(\.name), ["sharedLibraryGet", "sharedLibraryDeleteCard", "sharedLibraryGet"])
        XCTAssertEqual(client.requests[1].data["libraryID"] as? String, libraryID)
        XCTAssertEqual(client.requests[1].data["cardID"] as? String, deletedID)
        XCTAssertEqual(client.requests[2].data["libraryID"] as? String, libraryID)
        XCTAssertEqual(store.cards.map(\.id), [classmateCardID])
        XCTAssertEqual(store.library?.cardCount, 1)
        XCTAssertEqual(store.libraries.first?.cardCount, 1)
        XCTAssertFalse(store.isBusy)
        XCTAssertNil(store.errorMessage)
    }

    func testRemovingMembershipChoosesOwnerOrMemberEndpointAndClearsOnlyTarget() async throws {
        for isOwner in [true, false] {
            let target = libraryPayload(cardCount: 1, isOwner: isOwner)
            let client = ImmediateLibraryClient(responses: [
                ["libraries": [target, libraryPayload(id: otherLibraryID)]],
                ["library": target, "cards": [cardPayload()]],
                [isOwner ? "deleted" : "left": true]
            ])
            let store = SharedLibraryStore(client: client, userID: { "student-a" }, observeAuth: false)
            await store.refresh()
            await store.open(libraryID)
            let selectedLibrary = try XCTUnwrap(store.library)

            let removed = await store.removeMembership(selectedLibrary)

            XCTAssertTrue(removed)
            XCTAssertEqual(client.requests.map(\.name), ["sharedLibraryList", "sharedLibraryGet", isOwner ? "sharedLibraryDelete" : "sharedLibraryLeave"])
            XCTAssertEqual(client.requests.last?.data["libraryID"] as? String, libraryID)
            XCTAssertEqual(store.libraries.map(\.id), [otherLibraryID])
            XCTAssertNil(store.library)
            XCTAssertTrue(store.cards.isEmpty)
            XCTAssertFalse(store.isBusy)
            XCTAssertNil(store.errorMessage)
        }
    }

    func testDeniedOrFailedMutationPreservesExistingCardsAndMemberships() async throws {
        let errors: [Error] = [
            NSError(domain: FunctionsErrorDomain, code: FunctionsErrorCode.permissionDenied.rawValue),
            URLError(.notConnectedToInternet)
        ]
        for error in errors {
            let client = ImmediateLibraryClient(responses: [
                ["libraries": [libraryPayload(cardCount: 1), libraryPayload(id: otherLibraryID)]],
                ["library": libraryPayload(cardCount: 1), "cards": [cardPayload()]]
            ], terminalError: error)
            let store = SharedLibraryStore(client: client, userID: { "student-a" }, observeAuth: false)
            await store.refresh()
            await store.open(libraryID)
            let selectedLibrary = try XCTUnwrap(store.library)
            let originalLibraries = store.libraries
            let originalCards = store.cards

            let deleted = await store.deleteCard(libraryID: libraryID, cardID: uppercaseUUID.lowercased())

            XCTAssertFalse(deleted)
            XCTAssertEqual(store.libraries, originalLibraries)
            XCTAssertEqual(store.library, selectedLibrary)
            XCTAssertEqual(store.cards, originalCards)
            XCTAssertNotNil(store.errorMessage)
            XCTAssertFalse(store.isBusy)

            let removed = await store.removeMembership(selectedLibrary)

            XCTAssertFalse(removed)
            XCTAssertEqual(store.libraries, originalLibraries)
            XCTAssertEqual(store.library, selectedLibrary)
            XCTAssertEqual(store.cards, originalCards)
            XCTAssertNotNil(store.errorMessage)
            XCTAssertFalse(store.isBusy)
            XCTAssertEqual(client.requests.map(\.name), ["sharedLibraryList", "sharedLibraryGet", "sharedLibraryDeleteCard", "sharedLibraryDelete"])
        }
    }

    func testMalformedResponseLeavesStoreUsableAndReportsAReadableError() async {
        let invalidResponses: [Any] = ["not an object", ["libraries": "not an array"], ["libraries": [["id": libraryID]]]]
        for invalidResponse in invalidResponses {
            let client = ImmediateLibraryClient(responses: [invalidResponse, ["libraries": [libraryPayload()]]])
            let store = SharedLibraryStore(client: client, userID: { "student-a" }, observeAuth: false)

            await store.refresh()

            XCTAssertTrue(store.libraries.isEmpty)
            XCTAssertFalse(store.isBusy)
            XCTAssertEqual(store.errorMessage, SharedLibraryError.invalidResponse.localizedDescription)

            await store.refresh()
            XCTAssertEqual(store.libraries.map(\.id), [libraryID])
            XCTAssertNil(store.errorMessage)
        }
    }

    func testOpenRejectsResponseForADifferentLibrary() async {
        let client = ImmediateLibraryClient(responses: [
            ["library": libraryPayload(id: otherLibraryID, cardCount: 1), "cards": [cardPayload()]]
        ])
        let store = SharedLibraryStore(client: client, userID: { "student-a" }, observeAuth: false)

        await store.open(libraryID)

        XCTAssertEqual(client.requests.first?.data["libraryID"] as? String, libraryID)
        XCTAssertNil(store.library)
        XCTAssertTrue(store.cards.isEmpty)
        XCTAssertTrue(store.libraries.isEmpty)
        XCTAssertEqual(store.errorMessage, SharedLibraryError.invalidResponse.localizedDescription)
        XCTAssertFalse(store.isBusy)
    }

    func testUnauthenticatedRequestsNeverReachTheClient() async {
        let client = ImmediateLibraryClient(responses: [])
        let store = SharedLibraryStore(client: client, userID: { nil }, observeAuth: false)

        await store.refresh()
        let created = await store.create(title: "Friends", courseID: "ap-biology", requestID: uppercaseUUID)
        let joined = await store.join(code: "A1B2C3D4E5F61234ABCD")
        await store.open(libraryID)

        XCTAssertFalse(created)
        XCTAssertFalse(joined)
        XCTAssertTrue(client.requests.isEmpty)
        XCTAssertFalse(store.isSignedIn)
        XCTAssertFalse(store.isBusy)
        XCTAssertEqual(store.errorMessage, SharedLibraryError.signInRequired.localizedDescription)
    }

    func testAccountResetClearsAllPrivateState() async {
        var signedInUser: String? = "student-a"
        let client = ImmediateLibraryClient(responses: [
            ["libraries": [libraryPayload(cardCount: 1)]],
            ["library": libraryPayload(cardCount: 1), "cards": [cardPayload()]]
        ])
        let store = SharedLibraryStore(client: client, userID: { signedInUser }, observeAuth: false)
        await store.refresh()
        await store.open(libraryID)
        XCTAssertFalse(store.libraries.isEmpty)
        XCTAssertFalse(store.cards.isEmpty)
        XCTAssertNotNil(store.library)
        store.errorMessage = "An error from the previous account"

        signedInUser = nil
        store.resetForAccountChange()

        XCTAssertTrue(store.libraries.isEmpty)
        XCTAssertTrue(store.cards.isEmpty)
        XCTAssertNil(store.library)
        XCTAssertNil(store.errorMessage)
        XCTAssertFalse(store.isSignedIn)
        XCTAssertFalse(store.isBusy)

        signedInUser = "student-b"
        store.resetForAccountChange()
        XCTAssertTrue(store.isSignedIn)
        XCTAssertTrue(store.libraries.isEmpty)
    }

    func testInitialAuthCallbackForSameUserPreservesLoadedLibrary() async {
        let client = ImmediateLibraryClient(responses: [
            ["libraries": [libraryPayload(cardCount: 1)]],
            ["library": libraryPayload(cardCount: 1), "cards": [cardPayload()]]
        ])
        let store = SharedLibraryStore(client: client, userID: { "student-a" }, observeAuth: false)
        await store.refresh()
        await store.open(libraryID)

        // Firebase immediately reports the current identity when its listener is
        // attached; a late delivery must not erase a faster initial fetch.
        store.receiveAuthState("student-a")

        XCTAssertEqual(store.libraries.map(\.id), [libraryID])
        XCTAssertEqual(store.library?.id, libraryID)
        XCTAssertEqual(store.cards.map(\.id), [uppercaseUUID.lowercased()])
        XCTAssertTrue(store.isSignedIn)
        XCTAssertFalse(store.isBusy)
        XCTAssertNil(store.errorMessage)
    }

    func testAccountRevisionChangesForActualIdentityResetsIncludingDirectAccountSwitch() async {
        var uid: String? = "student-a"
        let client = ImmediateLibraryClient(responses: [
            ["library": libraryPayload(cardCount: 1), "cards": [cardPayload()]]
        ])
        let store = SharedLibraryStore(client: client, userID: { uid }, observeAuth: false)
        await store.open(libraryID)
        XCTAssertEqual(store.accountRevision, 0)

        store.receiveAuthState("student-a")
        store.resetForAccountChange()
        XCTAssertEqual(store.accountRevision, 0, "The initial/repeated same-account callback must not dismiss a private sheet.")
        XCTAssertEqual(store.cards.count, 1)

        uid = "student-b"
        store.resetForAccountChange()
        XCTAssertEqual(store.accountRevision, 1, "A direct account switch must invalidate copied routes even though isSignedIn stays true.")
        XCTAssertTrue(store.isSignedIn)
        XCTAssertNil(store.library)
        XCTAssertTrue(store.cards.isEmpty)
        store.receiveAuthState("student-b")
        XCTAssertEqual(store.accountRevision, 1)

        uid = nil
        store.resetForAccountChange()
        XCTAssertEqual(store.accountRevision, 2)
        store.resetForAccountChange()
        XCTAssertEqual(store.accountRevision, 2)
        uid = "student-a"
        store.resetForAccountChange()
        XCTAssertEqual(store.accountRevision, 3)
        XCTAssertTrue(store.cards.isEmpty)
    }

    func testDelayedAuthTransitionsInvalidateRequestEvenWhenCurrentUserAlreadyMatchesAgain() async {
        let started = expectation(description: "Request before delayed auth callbacks started")
        let client = ControlledLibraryClient { _ in started.fulfill() }
        defer { client.cancelPending() }
        // Current auth has already returned to A before the queued sign-out and
        // sign-in callbacks execute. Their captured identities still matter.
        let store = SharedLibraryStore(client: client, userID: { "student-a" }, observeAuth: false)
        let task = Task { await store.refresh() }
        await fulfillment(of: [started], timeout: 2)

        store.receiveAuthState(nil)
        XCTAssertFalse(store.isSignedIn)
        store.receiveAuthState("student-a")
        XCTAssertTrue(store.isSignedIn)
        client.succeed(request: 0, with: ["libraries": [libraryPayload()]])
        await task.value

        XCTAssertTrue(store.libraries.isEmpty)
        XCTAssertNil(store.library)
        XCTAssertTrue(store.cards.isEmpty)
        XCTAssertFalse(store.isBusy)
        XCTAssertNil(store.errorMessage)
    }

    func testOldAccountSuccessCannotPopulateNewAccountOrClearItsBusyState() async {
        var signedInUser: String? = "student-a"
        let oldRequest = expectation(description: "Old account request started")
        let newRequest = expectation(description: "New account request started")
        let client = ControlledLibraryClient { index in
            if index == 0 { oldRequest.fulfill() }
            if index == 1 { newRequest.fulfill() }
        }
        defer { client.cancelPending() }
        let store = SharedLibraryStore(client: client, userID: { signedInUser }, observeAuth: false)
        let oldTask = Task { await store.refresh() }
        await fulfillment(of: [oldRequest], timeout: 2)

        signedInUser = "student-b"
        store.resetForAccountChange()
        let newTask = Task { await store.refresh() }
        await fulfillment(of: [newRequest], timeout: 2)

        client.succeed(request: 0, with: ["libraries": [libraryPayload()]])
        await oldTask.value
        XCTAssertTrue(store.libraries.isEmpty)
        XCTAssertTrue(store.isBusy, "The old response must not finish the new account's request.")
        XCTAssertNil(store.errorMessage)

        client.succeed(request: 1, with: ["libraries": [libraryPayload(id: otherLibraryID)]])
        await newTask.value
        XCTAssertEqual(store.libraries.map(\.id), [otherLibraryID])
        XCTAssertFalse(store.isBusy)
        XCTAssertNil(store.errorMessage)
    }

    func testOldAccountFailureCannotOverwriteCurrentAccountError() async {
        var signedInUser: String? = "student-a"
        let started = expectation(description: "Library request started")
        let client = ControlledLibraryClient { _ in started.fulfill() }
        defer { client.cancelPending() }
        let store = SharedLibraryStore(client: client, userID: { signedInUser }, observeAuth: false)
        let task = Task { await store.open(libraryID) }
        await fulfillment(of: [started], timeout: 2)

        signedInUser = "student-b"
        store.resetForAccountChange()
        store.errorMessage = "A message for the current account"
        client.fail(request: 0, with: URLError(.notConnectedToInternet))
        await task.value

        XCTAssertEqual(store.errorMessage, "A message for the current account")
        XCTAssertTrue(store.libraries.isEmpty)
        XCTAssertTrue(store.cards.isEmpty)
        XCTAssertNil(store.library)
        XCTAssertFalse(store.isBusy)
    }

    func testSigningOutAndBackIntoSameAccountStillRejectsPreviousSessionResponse() async {
        var signedInUser: String? = "student-a"
        let started = expectation(description: "Previous session request started")
        let client = ControlledLibraryClient { _ in started.fulfill() }
        defer { client.cancelPending() }
        let store = SharedLibraryStore(client: client, userID: { signedInUser }, observeAuth: false)
        let task = Task { await store.refresh() }
        await fulfillment(of: [started], timeout: 2)

        signedInUser = nil
        store.resetForAccountChange()
        signedInUser = "student-a"
        store.resetForAccountChange()
        client.succeed(request: 0, with: ["libraries": [libraryPayload()]])
        await task.value

        XCTAssertTrue(store.isSignedIn)
        XCTAssertTrue(store.libraries.isEmpty)
        XCTAssertNil(store.errorMessage)
        XCTAssertFalse(store.isBusy)
    }

    func testSecondMutationIsRejectedWhileARequestIsPending() async {
        let started = expectation(description: "First mutation started")
        let client = ControlledLibraryClient { _ in started.fulfill() }
        defer { client.cancelPending() }
        let store = SharedLibraryStore(client: client, userID: { "student-a" }, observeAuth: false)
        let firstTask = Task { await store.join(code: "A1B2C3D4E5F61234ABCD") }
        await fulfillment(of: [started], timeout: 2)

        let secondResult = await store.create(title: "Another library", courseID: "ap-biology", requestID: uppercaseUUID)

        XCTAssertFalse(secondResult)
        XCTAssertEqual(client.requests.count, 1)
        XCTAssertTrue(store.isBusy)
        client.succeed(request: 0, with: ["library": libraryPayload()])
        let firstResult = await firstTask.value
        XCTAssertTrue(firstResult)
        XCTAssertFalse(store.isBusy)
    }

    func testUnobservedAccountSwitchRejectsPrivateCardBeforeSendingRequest() async {
        var uid: String? = "student-a"
        let client = ImmediateLibraryClient(responses: [["library": libraryPayload(cardCount: 1), "cards": [cardPayload()]]])
        let store = SharedLibraryStore(client: client, userID: { uid }, observeAuth: false)
        await store.open(libraryID)
        uid = "student-b"
        let saved = await store.saveCard(libraryID: libraryID, cardID: uppercaseUUID, question: "A private draft", answer: "Private answer", unit: "Unit 2", expectedVersion: 1, requestID: UUID().uuidString)
        XCTAssertFalse(saved)
        XCTAssertEqual(client.requests.count, 1)
        XCTAssertTrue(store.cards.isEmpty)
        XCTAssertNil(store.library)
        XCTAssertEqual(store.accountRevision, 1)
    }

    func testVersionedCardSaveAndDeleteSendCapturedVersionAndNormalizedRetryIdentity() async throws {
        var versioned = cardPayload(); versioned["version"] = 3
        let client = ImmediateLibraryClient(responses: [
            ["card": versioned], ["library": libraryPayload(cardCount: 1), "cards": [versioned]],
            ["deleted": true], ["library": libraryPayload(), "cards": [[String: Any]]()]
        ])
        let store = SharedLibraryStore(client: client, userID: { "student-a" }, observeAuth: false)
        let saved = await store.saveCard(libraryID: libraryID, cardID: uppercaseUUID, question: "Why use a control?", answer: "To make a comparison.", unit: "Unit 3", expectedVersion: 2, requestID: uppercaseUUID)
        XCTAssertTrue(saved)
        XCTAssertEqual(client.requests[0].data["expectedVersion"] as? Int, 2)
        XCTAssertEqual(client.requests[0].data["requestID"] as? String, uppercaseUUID.lowercased())
        let captured = try XCTUnwrap(store.cards.first)
        XCTAssertEqual(captured.currentVersion, 3)
        let deleted = await store.deleteCard(libraryID: libraryID, cardID: uppercaseUUID, expectedVersion: captured.currentVersion)
        XCTAssertTrue(deleted)
        XCTAssertEqual(client.requests[2].data["cardID"] as? String, uppercaseUUID.lowercased())
        XCTAssertEqual(client.requests[2].data["expectedVersion"] as? Int, 3)
        XCTAssertTrue(store.cards.isEmpty)
        let legacy = try SharedLibraryResponse.decode(SharedStudyCard.self, from: cardPayload())
        XCTAssertEqual(legacy.currentVersion, 1)
    }

    func testMalformedLibraryAndCardValuesAreRejectedWithoutReplacingValidList() async {
        var invalidCard = cardPayload(); invalidCard["version"] = 0
        var oversizedCard = cardPayload(); oversizedCard["answer"] = String(repeating: "x", count: 2_001)
        let client = ImmediateLibraryClient(responses: [
            ["libraries": [libraryPayload()]],
            ["libraries": [libraryPayload(cardCount: -1)]],
            ["libraries": [libraryPayload(), libraryPayload()]],
            ["library": libraryPayload(cardCount: 1), "cards": [invalidCard]],
            ["library": libraryPayload(cardCount: 1), "cards": [oversizedCard]]
        ])
        let store = SharedLibraryStore(client: client, userID: { "student-a" }, observeAuth: false)
        await store.refresh()
        for _ in 0..<2 {
            await store.refresh()
            XCTAssertEqual(store.libraries.count, 1)
            XCTAssertEqual(store.libraries.first?.cardCount, 0)
            XCTAssertNotNil(store.errorMessage)
        }
        for _ in 0..<2 {
            await store.open(libraryID)
            XCTAssertNil(store.library)
            XCTAssertTrue(store.cards.isEmpty)
            XCTAssertNotNil(store.errorMessage)
        }
    }

    func testCanceledTaskDropsSharedLibraryResponseAndInputValidationAvoidsTransport() async {
        let started = expectation(description: "Library refresh started")
        let client = ControlledLibraryClient { _ in started.fulfill() }
        let store = SharedLibraryStore(client: client, userID: { "student-a" }, observeAuth: false)
        let task = Task { await store.refresh() }
        await fulfillment(of: [started], timeout: 2)
        task.cancel()
        client.succeed(request: 0, with: ["libraries": [libraryPayload()]])
        await task.value
        XCTAssertTrue(store.libraries.isEmpty)
        XCTAssertFalse(store.isBusy)
        XCTAssertNil(store.errorMessage)
        let invalid = await store.saveCard(libraryID: libraryID, cardID: uppercaseUUID, question: "Question", answer: "Answer", unit: "", expectedVersion: 0)
        XCTAssertFalse(invalid)
        XCTAssertEqual(client.requests.count, 1)
    }

    private func libraryPayload(id: String? = nil, cardCount: Int = 0, memberCount: Int = 1, isOwner: Bool = true) -> [String: Any] {
        var payload: [String: Any] = [
            "id": id ?? libraryID, "title": "Biology friends", "courseID": "ap-biology",
            "cardCount": cardCount, "memberCount": memberCount, "isOwner": isOwner,
            "updatedAt": 1_790_000_000_000.0
        ]
        if isOwner { payload["inviteCode"] = "A1B2C3D4E5F61234ABCD" }
        else { payload["inviteCode"] = NSNull() }
        return payload
    }

    private func cardPayload(id: String? = nil) -> [String: Any] {
        [
            "id": id ?? uppercaseUUID.lowercased(), "question": "Why use a control?",
            "answer": "To make a comparison.", "unit": "Unit 3", "canEdit": true
        ]
    }
}

private struct LibraryClientRequest {
    let name: String
    let data: [String: Any]
}

/// Test-only transport: no Firebase configuration, user account, or network.
@MainActor
private final class ImmediateLibraryClient: SharedLibraryCalling {
    private(set) var requests: [LibraryClientRequest] = []
    private var responses: [Any]
    private let terminalError: Error?

    init(responses: [Any], terminalError: Error? = nil) {
        self.responses = responses
        self.terminalError = terminalError
    }

    func call(_ name: String, data: [String: Any]) async throws -> Any {
        requests.append(LibraryClientRequest(name: name, data: data))
        guard !responses.isEmpty else {
            if let terminalError { throw terminalError }
            XCTFail("Unexpected library request: \(name)")
            throw SharedLibraryError.invalidResponse
        }
        return responses.removeFirst()
    }
}

/// Holds each response until the test explicitly releases it, so account changes
/// are checked deterministically without delays or live authentication.
@MainActor
private final class ControlledLibraryClient: SharedLibraryCalling {
    private(set) var requests: [LibraryClientRequest] = []
    private var pending: [Int: CheckedContinuation<Any, Error>] = [:]
    private let onRequest: (Int) -> Void

    init(onRequest: @escaping (Int) -> Void) { self.onRequest = onRequest }

    func call(_ name: String, data: [String: Any]) async throws -> Any {
        let index = requests.count
        requests.append(LibraryClientRequest(name: name, data: data))
        return try await withCheckedThrowingContinuation { continuation in
            pending[index] = continuation
            onRequest(index)
        }
    }

    func succeed(request index: Int, with value: Any) {
        guard let continuation = pending.removeValue(forKey: index) else {
            XCTFail("No pending request at index \(index)")
            return
        }
        continuation.resume(returning: value)
    }

    func fail(request index: Int, with error: Error) {
        guard let continuation = pending.removeValue(forKey: index) else {
            XCTFail("No pending request at index \(index)")
            return
        }
        continuation.resume(throwing: error)
    }

    func cancelPending() {
        let continuations = pending.values
        pending.removeAll()
        for continuation in continuations { continuation.resume(throwing: CancellationError()) }
    }
}
