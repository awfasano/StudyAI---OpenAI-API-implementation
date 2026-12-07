import XCTest
@testable import StudyAI

final class PublicPackProgressTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_796_000_000)

    private func summary(_ id: String, course: String = "ap-biology", daysOld: Double = 60, version: Int = 1) -> PublicStudyPackSummary {
        PublicStudyPackSummary(id: id, version: version, courseID: course, title: "Pack \(id)", summary: "Summary",
                               cardCount: 10, questionCount: 4,
                               updatedAt: ((now.timeIntervalSince1970 - daysOld * 86_400) * 1000).rounded())
    }

    private func attempt(_ packID: String, version: Int = 1, correct: Int, total: Int = 4) -> StudyAttempt {
        let questions = (0..<total).map {
            APTestQuestion(id: "public-pack:\(packID):v\(version):question:q\($0)", unitNumber: 0, prompt: "Q\($0)",
                           options: ["A", "B", "C", "D"], correctOptionIndex: 0, explanation: "Because.")
        }
        let test = APPracticeTest(id: "public-pack:\(packID):v\(version)", title: "Pack", courseID: "ap-biology", summary: "", questions: questions)
        var answers: [String: Int] = [:]
        for (index, question) in questions.enumerated() { answers[question.id] = index < correct ? 0 : 1 }
        return StudyAttempt(id: UUID(), test: test, questions: questions, answers: answers, completedAt: now)
    }

    func testBestScoreUsesHighestRatioAcrossEditions() {
        let attempts = [attempt("cells", correct: 1), attempt("cells", version: 2, correct: 3), attempt("other", correct: 4)]
        XCTAssertEqual(PublicPackProgress.bestScore(packID: "cells", attempts: attempts), .init(correct: 3, total: 4))
        XCTAssertNil(PublicPackProgress.bestScore(packID: "cell", attempts: attempts), "Pack IDs must not prefix-match")
        XCTAssertEqual(PublicPackProgress.bestScore(packID: "cells", attempts: attempts)?.label, "Best 3/4")
    }

    func testNewUntilOpenedAndOnlyWithinWindow() {
        let fresh = summary("fresh", daysOld: 3)
        XCTAssertTrue(PublicPackProgress.isNew(fresh, opened: [], now: now))
        XCTAssertFalse(PublicPackProgress.isNew(fresh, opened: ["fresh"], now: now))
        XCTAssertFalse(PublicPackProgress.isNew(summary("old", daysOld: 30), opened: [], now: now))
    }

    func testAcceptsSecondTimestamps() {
        let seconds = PublicStudyPackSummary(id: "s", version: 1, courseID: "ap-biology", title: "S", summary: "S",
                                             cardCount: 1, questionCount: 1, updatedAt: (now.timeIntervalSince1970 - 86_400).rounded())
        XCTAssertTrue(PublicPackProgress.isNew(seconds, opened: [], now: now))
    }

    func testRecommendedOrdersNewThenUnquizzedThenWeakest() {
        let packs = [summary("mastered"), summary("weak"), summary("untried"), summary("fresh", daysOld: 2),
                     summary("calc", course: "ap-calculus-ab", daysOld: 1)]
        let attempts = [attempt("mastered", correct: 4), attempt("weak", correct: 1)]
        let picks = PublicPackProgress.recommended(packs, courseID: "ap-biology", opened: [], attempts: attempts, now: now, limit: 4)
        XCTAssertEqual(picks.map(\.id), ["fresh", "untried", "weak", "mastered"])
        XCTAssertEqual(PublicPackProgress.recommended(packs, courseID: "ap-biology", opened: [], attempts: attempts, now: now).count, 3)
    }

    func testOpenedStoreDeduplicates() {
        let name = "PublicPackProgressTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let store = PublicPackOpenedStore(defaults: defaults)
        store.markOpened("a"); store.markOpened("a"); store.markOpened("b")
        XCTAssertEqual(store.openedIDs, ["a", "b"])
    }

    func testContentsLabelOmitsEmptyParts() {
        func pack(_ cards: Int, _ questions: Int) -> PublicStudyPackSummary {
            PublicStudyPackSummary(id: "x", version: 1, courseID: "ap-biology", title: "X", summary: "X", cardCount: cards, questionCount: questions, updatedAt: 0)
        }
        XCTAssertEqual(pack(8, 12).contentsLabel, "8 cards · 12 questions")
        XCTAssertEqual(pack(0, 12).contentsLabel, "12 questions")
        XCTAssertEqual(pack(1, 1).contentsLabel, "1 card · 1 question")
        XCTAssertEqual(pack(0, 0).contentsLabel, "Notes")
    }
}
