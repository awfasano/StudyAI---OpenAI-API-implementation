import XCTest
@testable import StudyAI

final class PracticeSessionTests: XCTestCase {
    private let cards = [
        StudyPracticeCard(id: "one", question: "One?", answer: "First"),
        StudyPracticeCard(id: "two", question: "Two?", answer: "Second"),
        StudyPracticeCard(id: "three", question: "Three?", answer: "Third")
    ]

    func testCannotRateBeforeRevealingOrRateTheWrongCard() {
        var session = StudyPracticeSession(cards: cards)
        session.rate(.gotIt, for: "one")
        XCTAssertEqual(session.reviewedCount, 0)

        session.revealAnswer()
        session.rate(.gotIt, for: "two")
        XCTAssertEqual(session.reviewedCount, 0)
        XCTAssertEqual(session.rememberedCount, 0)
    }

    func testRatingAdvancesOnceAndKeepsSummaryCountsConsistent() {
        var session = StudyPracticeSession(cards: cards)
        session.revealAnswer()
        session.rate(.gotIt, for: "one")
        session.rate(.gotIt, for: "one")
        XCTAssertEqual(session.reviewedCount, 1)
        XCTAssertEqual(session.progress, 1.0 / 3.0, accuracy: 0.0001)
        XCTAssertFalse(session.isAnswerRevealed)

        session.revealAnswer()
        session.rate(.reviewAgain, for: "two")
        session.revealAnswer()
        session.rate(.gotIt, for: "three")

        XCTAssertTrue(session.isComplete)
        XCTAssertNil(session.currentCard)
        XCTAssertEqual(session.progress, 1)
        XCTAssertEqual(session.rememberedCount, 2)
        XCTAssertEqual(session.missedCards, [cards[1]])
        XCTAssertEqual(session.rememberedCount + session.missedCards.count, session.reviewedCount)

        session.revealAnswer()
        session.rate(.reviewAgain, for: "three")
        XCTAssertEqual(session.reviewedCount, 3)
    }

    func testRetryUsesOnlyMissedCardsAndResetsRoundCounts() {
        var session = StudyPracticeSession(cards: cards)
        for card in cards {
            session.revealAnswer()
            session.rate(card.id == "two" ? .gotIt : .reviewAgain, for: card.id)
        }

        session.retryMissedCards()
        XCTAssertEqual(session.cards, [cards[0], cards[2]])
        XCTAssertEqual(session.roundNumber, 2)
        XCTAssertEqual(session.reviewedCount, 0)
        XCTAssertEqual(session.rememberedCount, 0)
        XCTAssertEqual(session.progress, 0)
        XCTAssertTrue(session.missedCards.isEmpty)
        XCTAssertFalse(session.isAnswerRevealed)

        session.revealAnswer()
        session.rate(.reviewAgain, for: "one")
        session.revealAnswer()
        session.rate(.gotIt, for: "three")
        XCTAssertEqual(session.rememberedCount, 1)
        XCTAssertEqual(session.missedCards, [cards[0]])
        session.retryMissedCards()
        XCTAssertEqual(session.cards, [cards[0]])
        XCTAssertEqual(session.roundNumber, 3)
    }

    func testRetryCannotDiscardAnUnfinishedRound() {
        var session = StudyPracticeSession(cards: cards)
        session.revealAnswer()
        session.rate(.reviewAgain, for: "one")
        session.retryMissedCards()
        XCTAssertEqual(session.cards, cards)
        XCTAssertEqual(session.currentCard?.id, "two")
        XCTAssertEqual(session.roundNumber, 1)
    }

    func testRestartRestoresOriginalDeckAfterRetry() {
        var session = StudyPracticeSession(cards: cards)
        for card in cards {
            session.revealAnswer()
            session.rate(card.id == "two" ? .reviewAgain : .gotIt, for: card.id)
        }
        session.retryMissedCards()
        session.revealAnswer()
        session.restart()

        XCTAssertEqual(session.cards, cards)
        XCTAssertEqual(session.roundNumber, 1)
        XCTAssertEqual(session.currentCard, cards.first)
        XCTAssertEqual(session.progress, 0)
        XCTAssertEqual(session.rememberedCount, 0)
        XCTAssertTrue(session.missedCards.isEmpty)
        XCTAssertFalse(session.isAnswerRevealed)
    }

    func testPerfectRoundCannotStartAnEmptyRetry() {
        var session = StudyPracticeSession(cards: cards)
        for card in cards {
            session.revealAnswer()
            session.rate(.gotIt, for: card.id)
        }
        session.retryMissedCards()
        XCTAssertTrue(session.isComplete)
        XCTAssertEqual(session.cards, cards)
        XCTAssertEqual(session.rememberedCount, 3)
        XCTAssertEqual(session.roundNumber, 1)
    }

    func testEmptyDeckIsSafeAndComplete() {
        var session = StudyPracticeSession(cards: [])
        session.revealAnswer()
        session.rate(.gotIt, for: "missing")
        session.retryMissedCards()
        session.restart()
        XCTAssertTrue(session.isComplete)
        XCTAssertNil(session.currentCard)
        XCTAssertEqual(session.reviewedCount, 0)
        XCTAssertEqual(session.progress, 1)
    }

    func testCheckpointAndCodableRoundTripsPreserveRevealRatingsRetryAndRestart() throws {
        var session = StudyPracticeSession(cards: cards)
        func assertRoundTrip(_ value: StudyPracticeSession) throws {
            XCTAssertTrue(value.isValid(originalCards: cards))
            let encoded = try JSONEncoder().encode(value)
            let decoded = try JSONDecoder().decode(StudyPracticeSession.self, from: encoded)
            XCTAssertEqual(decoded, value)
            let checkpointData = try JSONEncoder().encode(value.checkpoint(title: "My deck"))
            let checkpoint = try JSONDecoder().decode(StudyPracticeCheckpoint.self, from: checkpointData)
            XCTAssertEqual(StudyPracticeSession.restore(checkpoint, cards: cards, title: "My deck"), value)
        }
        session.revealAnswer()
        try assertRoundTrip(session)
        session.rate(.reviewAgain, for: "one")
        try assertRoundTrip(session)
        session.revealAnswer()
        session.rate(.gotIt, for: "two")
        session.revealAnswer()
        session.rate(.reviewAgain, for: "three")
        try assertRoundTrip(session)
        session.retryMissedCards()
        session.revealAnswer()
        session.rate(.gotIt, for: "one")
        try assertRoundTrip(session)
        session.restart()
        try assertRoundTrip(session)
    }

    func testCheckpointIdentityChangesWithTitleOrderOrCardContent() {
        let identity = StudyPracticeSession.checkpointID(cards: cards, title: "Deck")
        XCTAssertEqual(identity, StudyPracticeSession.checkpointID(cards: cards, title: "Deck"))
        XCTAssertNotEqual(identity, StudyPracticeSession.checkpointID(cards: cards, title: "Other deck"))
        XCTAssertNotEqual(identity, StudyPracticeSession.checkpointID(cards: cards.reversed(), title: "Deck"))
        var changed = cards
        changed[0] = StudyPracticeCard(id: "one", question: "One?", answer: "A revised explanation")
        XCTAssertNotEqual(identity, StudyPracticeSession.checkpointID(cards: changed, title: "Deck"))
        let checkpoint = StudyPracticeSession(cards: cards).checkpoint(title: "Deck")
        XCTAssertNil(StudyPracticeSession.restore(checkpoint, cards: changed, title: "Deck"))
    }

    func testMalformedCheckpointsCannotRestoreInvalidIndicesCountsCardsOrRoundState() throws {
        var session = StudyPracticeSession(cards: cards)
        session.revealAnswer()
        session.rate(.reviewAgain, for: "one")
        let data = try JSONEncoder().encode(session.checkpoint(title: "Deck"))
        let valid = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let invalidChanges: [(String, Any)] = [
            ("currentIndex", -1), ("currentIndex", 4), ("rememberedCount", -1), ("rememberedCount", 2),
            ("missedIDs", ["two"]), ("missedIDs", ["one", "one"]), ("missedIDs", ["unknown"]),
            ("cardIDs", ["one", "three", "two"]), ("cardIDs", ["one", "one", "three"]),
            ("cardIDs", ["one", "unknown", "three"]), ("roundNumber", 0), ("roundNumber", Int.max),
            ("schemaVersion", 99), ("deckID", "different-deck")
        ]
        for (key, value) in invalidChanges {
            var object = valid
            object[key] = value
            let checkpoint = try JSONDecoder().decode(StudyPracticeCheckpoint.self, from: JSONSerialization.data(withJSONObject: object))
            XCTAssertNil(StudyPracticeSession.restore(checkpoint, cards: cards, title: "Deck"), key)
        }
        while let card = session.currentCard { session.revealAnswer(); session.rate(.gotIt, for: card.id) }
        var completed = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(session.checkpoint(title: "Deck"))) as? [String: Any])
        completed["isAnswerRevealed"] = true
        let invalidReveal = try JSONDecoder().decode(StudyPracticeCheckpoint.self, from: JSONSerialization.data(withJSONObject: completed))
        XCTAssertNil(StudyPracticeSession.restore(invalidReveal, cards: cards, title: "Deck"))
    }

    func testFullDecodedSessionRejectsChangedOriginalCardsAndImpossibleRatings() throws {
        var session = StudyPracticeSession(cards: cards)
        session.revealAnswer()
        session.rate(.gotIt, for: "one")
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(session)) as? [String: Any])
        object["rememberedCount"] = 3
        let invalid = try JSONDecoder().decode(StudyPracticeSession.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertFalse(invalid.isValid(originalCards: cards))
        XCTAssertFalse(session.isValid(originalCards: Array(cards.dropLast())))
        let duplicates = [cards[0], cards[0]]
        XCTAssertFalse(StudyPracticeSession(cards: duplicates).isValid(originalCards: duplicates))
    }

    func testCheckpointStoresIdentifiersWithoutRepeatingPrivateCardContent() throws {
        let longAnswer = String(repeating: "a detailed explanation ", count: 300)
        let largeDeck = (0..<100).map { StudyPracticeCard(id: "card-\($0)", question: "Question \($0)", answer: longAnswer) }
        let session = StudyPracticeSession(cards: largeDeck)
        let data = try JSONEncoder().encode(session.checkpoint(title: "Large deck"))
        XCTAssertLessThan(data.count, 10_000)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains(longAnswer))
        XCTAssertEqual(StudyPracticeSession.restore(session.checkpoint(title: "Large deck"), cards: largeDeck, title: "Large deck"), session)
    }

    @MainActor
    func testCheckpointPersistsAcrossStoreRelaunchAndRemainsAccountScoped() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var uid: String? = "student-a"
        let first = StudyProgressStore(directory: directory, userID: { uid }, observeAuth: false, sync: nil, automaticallySync: false)
        var session = StudyPracticeSession(cards: cards)
        session.revealAnswer()
        session.rate(.reviewAgain, for: "one")
        session.revealAnswer()
        let checkpoint = session.checkpoint(title: "Deck")
        XCTAssertTrue(first.saveCheckpoint(checkpoint, id: checkpoint.deckID))
        let restoredStore = StudyProgressStore(directory: directory, userID: { "student-a" }, observeAuth: false, sync: nil, automaticallySync: false)
        let saved = try XCTUnwrap(restoredStore.checkpoint(id: checkpoint.deckID, as: StudyPracticeCheckpoint.self))
        XCTAssertEqual(StudyPracticeSession.restore(saved, cards: cards, title: "Deck"), session)
        uid = "student-b"
        XCTAssertFalse(first.saveCheckpoint(checkpoint, id: checkpoint.deckID), "An auth change detected during saving cannot copy the old account's checkpoint.")
        XCTAssertNil(first.checkpoint(id: checkpoint.deckID, as: StudyPracticeCheckpoint.self))
        uid = "student-a"
        first.receiveAuthState("student-a")
        XCTAssertEqual(first.checkpoint(id: checkpoint.deckID, as: StudyPracticeCheckpoint.self), checkpoint)
    }
}

final class RegistrationProfilePayloadTests: XCTestCase {
    func testResumingExistingProfileOnlyWritesIdentityFields() {
        let data = AIcademyAppSession.registrationProfileData(
            firstName: "Casey", lastName: "Student", email: "casey@example.com",
            userID: "existing-user", profileExists: true, dailyUsageDate: "2026-09-19"
        )
        XCTAssertEqual(Set(data.keys), Set(["firstName", "lastName", "email", "uid"]))
        XCTAssertEqual(data["firstName"] as? String, "Casey")
        XCTAssertEqual(data["uid"] as? String, "existing-user")
        XCTAssertNil(data["plan"])
        XCTAssertNil(data["tokensRemaining"])
        XCTAssertNil(data["dailyGenerationCount"])
    }

    func testNewProfileReceivesOriginalFreePlanAndUsageDefaults() {
        let data = AIcademyAppSession.registrationProfileData(
            firstName: "Casey", lastName: "Student", email: "casey@example.com",
            userID: "new-user", profileExists: false, dailyUsageDate: "2026-09-19"
        )
        XCTAssertEqual(data["plan"] as? String, "free")
        XCTAssertEqual(data["subscriptionStatus"] as? String, "free")
        XCTAssertEqual(data["subscribed"] as? Bool, false)
        XCTAssertEqual(data["tokensRemaining"] as? Int, 0)
        XCTAssertEqual(data["tokensMonthly"] as? Int, 0)
        XCTAssertEqual(data["receivedTokens"] as? Bool, true)
        XCTAssertEqual(data["dailyUsageDate"] as? String, "2026-09-19")
        XCTAssertEqual(data["dailyGenerationCount"] as? Int, 0)
        XCTAssertEqual(data["dailyGrammarCount"] as? Int, 0)
        XCTAssertEqual(data["email"] as? String, "casey@example.com")
    }
}
