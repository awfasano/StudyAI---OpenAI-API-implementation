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
