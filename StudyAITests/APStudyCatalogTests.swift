import XCTest
@testable import StudyAI

final class APStudyCatalogTests: XCTestCase {
    func testCourseIDsRemainCompatibleWithSharedLibrariesAndGeneratorRouting() {
        let expected: [String: (String, String)] = [
            "ap-biology": ("Science", "Biology"),
            "ap-calculus-ab": ("Math", "Calculus"),
            "ap-us-history": ("History", "US History")
        ]
        XCTAssertEqual(Set(APStudyCatalog.courses.map(\.id)), Set(expected.keys))
        XCTAssertEqual(Set(APStudyCatalog.courses.map(\.id)).count, APStudyCatalog.courses.count)
        for course in APStudyCatalog.courses {
            XCTAssertEqual(course.subject, expected[course.id]?.0)
            XCTAssertEqual(course.field, expected[course.id]?.1)
            XCTAssertEqual(APStudyCatalog.course(id: course.id), course)
        }
        XCTAssertNil(APStudyCatalog.course(id: "unrecognized-course"))
    }

    func testEveryStarterCardBelongsToARealUnitAndCanBeStudiedOffline() {
        let allCards = APStudyCatalog.courses.flatMap(\.starterCards)
        XCTAssertEqual(allCards.count, 25)
        XCTAssertEqual(Set(allCards.map(\.id)).count, allCards.count)
        for course in APStudyCatalog.courses {
            let unitNumbers = Set(course.units.map(\.number))
            XCTAssertEqual(unitNumbers, Set(1...course.units.count))
            XCTAssertEqual(Set(course.starterCards.map(\.unitNumber)), unitNumbers)
            XCTAssertEqual(course.practiceCards.count, course.starterCards.count)
            for card in course.starterCards {
                XCTAssertTrue(card.id.hasPrefix(course.id + "-"))
                XCTAssertTrue(unitNumbers.contains(card.unitNumber))
                XCTAssertFalse(card.topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                XCTAssertFalse(card.skill.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                XCTAssertFalse(card.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                XCTAssertFalse(card.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                XCTAssertEqual(card.practiceCard.question, card.question)
                XCTAssertEqual(card.practiceCard.answer, card.answer)
            }

            var session = StudyPracticeSession(cards: course.practiceCards)
            for card in course.practiceCards {
                XCTAssertEqual(session.currentCard, card)
                session.revealAnswer()
                session.rate(.gotIt, for: card.id)
            }
            XCTAssertTrue(session.isComplete)
            XCTAssertEqual(session.rememberedCount, course.practiceCards.count)
            XCTAssertEqual(session.progress, 1)
        }
    }

    func testUnitFilteringDoesNotIncludeOtherUnitsOrInventUnknownUnits() {
        for course in APStudyCatalog.courses {
            for unit in course.units {
                let cards = course.cards(inUnit: unit.number)
                XCTAssertFalse(cards.isEmpty)
                XCTAssertTrue(cards.allSatisfy { $0.unitNumber == unit.number })
            }
            XCTAssertTrue(course.cards(inUnit: 0).isEmpty)
            XCTAssertTrue(course.cards(inUnit: course.units.count + 1).isEmpty)
        }
    }

    func testCourseReferencesAreOfficialAndPromptsPreserveIndependentPracticeScope() {
        for course in APStudyCatalog.courses {
            XCTAssertEqual(course.frameworkURL.scheme, "https")
            XCTAssertEqual(course.frameworkURL.host, "apcentral.collegeboard.org")
            XCTAssertTrue(course.frameworkURL.path.hasPrefix("/courses/"))
            XCTAssertTrue(course.generatorContext.contains(course.title))
            XCTAssertTrue(course.generatorContext.contains("original study material"))
            XCTAssertTrue(course.generatorContext.contains("official scoring rubric"))
        }
        XCTAssertTrue(APStudyCatalog.practiceNotice.contains("Not official AP questions"))
        XCTAssertTrue(APStudyCatalog.practiceNotice.contains("not affiliated"))
        // The current Biology framework renamed unit 2; avoid reintroducing the old label.
        XCTAssertEqual(APStudyCatalog.biology.units.first { $0.number == 2 }?.title, "Cells")
    }
}
