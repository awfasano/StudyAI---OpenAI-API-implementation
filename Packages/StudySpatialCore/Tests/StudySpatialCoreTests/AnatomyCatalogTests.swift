import XCTest
@testable import StudySpatialCore

final class AnatomyCatalogTests: XCTestCase {
    func testEveryOrganHasCompleteContentAndResolvableSources() {
        let parts = AnatomyPart.allCases
        let sources = AnatomyCatalog.sources
        let sourceIDs = Set(sources.map(\.id))
        XCTAssertEqual(parts.count, 12)
        XCTAssertEqual(Set(parts.map(\.id)).count, parts.count)
        XCTAssertEqual(Set(parts.map(\.name)).count, parts.count)
        XCTAssertEqual(sourceIDs.count, sources.count)
        for part in parts {
            for text in [part.name, part.location, part.function, part.connection, part.fact] {
                XCTAssertFalse(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, part.id)
            }
            XCTAssertFalse(part.sourceIDs.isEmpty, part.id)
            XCTAssertEqual(Set(part.sourceIDs).count, part.sourceIDs.count, part.id)
            XCTAssertTrue(Set(part.sourceIDs).isSubset(of: sourceIDs), part.id)
            XCTAssertNotEqual(part.system, .all, part.id)
        }
        for source in sources {
            XCTAssertEqual(source.url.scheme, "https")
            XCTAssertEqual(source.url.host, "openstax.org")
            XCTAssertTrue(source.url.path.hasPrefix("/books/anatomy-and-physiology-2e/pages/"))
            XCTAssertTrue(source.title.contains("OpenStax"))
        }
    }

    func testSystemFilteringCoversEveryOrganExactlyOnce() {
        let expected: [AnatomySystem: Set<AnatomyPart>] = [
            .nervous: [.brain],
            .respiratory: [.trachea, .leftLung, .rightLung],
            .cardiovascular: [.heart],
            .digestive: [.liver, .stomach, .smallIntestine, .largeIntestine],
            .urinary: [.leftKidney, .rightKidney, .bladder]
        ]
        XCTAssertEqual(AnatomySystem.allCases.count, expected.count + 1)
        XCTAssertEqual(Set(AnatomySystem.allCases.map(\.id)).count, AnatomySystem.allCases.count)
        for system in AnatomySystem.allCases {
            XCTAssertFalse(system.title.isEmpty)
            XCTAssertFalse(system.symbol.isEmpty)
            let filtered = AnatomyPart.allCases.filter { system == .all || $0.system == system }
            XCTAssertEqual(Set(filtered), system == .all ? Set(AnatomyPart.allCases) : expected[system])
        }
        XCTAssertEqual(expected.values.reduce(0) { $0 + $1.count }, AnatomyPart.allCases.count)
    }

    func testLateralityAndSchematicLimitationsStayExplicit() {
        let pairs: [(AnatomyPart, AnatomyPart)] = [(.leftLung, .rightLung), (.leftKidney, .rightKidney)]
        for (left, right) in pairs {
            XCTAssertTrue(left.name.hasPrefix("Left"))
            XCTAssertTrue(right.name.hasPrefix("Right"))
            XCTAssertTrue(left.location.contains("person's left"))
            XCTAssertTrue(right.location.contains("person's right"))
            XCTAssertEqual(left.system, right.system)
        }
        XCTAssertTrue(AnatomyPart.leftLung.fact.contains("two lobes"))
        XCTAssertTrue(AnatomyPart.rightLung.fact.contains("three lobes"))
        XCTAssertTrue(AnatomyPart.rightKidney.fact.contains("lower"))
        XCTAssertTrue(AnatomyPart.heart.location.contains("Between the lungs"))
        XCTAssertTrue(AnatomyCatalog.modelNote.contains("person's own sides"))
        XCTAssertTrue(AnatomyCatalog.modelNote.contains("their left appears on your right"))
        XCTAssertTrue(AnatomyCatalog.modelNote.contains("simplified"))
        XCTAssertTrue(AnatomyCatalog.modelNote.contains("not a complete anatomical atlas"))
    }

    func testQuestionsHaveUniqueChoicesValidKeysAndFullOrganCoverage() {
        let questions = AnatomyCatalog.questions
        XCTAssertGreaterThanOrEqual(questions.count, 12)
        XCTAssertEqual(Set(questions.map(\.id)).count, questions.count)
        XCTAssertEqual(Set(questions.map(\.prompt)).count, questions.count)
        XCTAssertEqual(Set(questions.map(\.part)), Set(AnatomyPart.allCases))
        for question in questions {
            XCTAssertEqual(question.options.count, 4, question.id)
            XCTAssertEqual(Set(question.options).count, question.options.count, question.id)
            XCTAssertTrue(question.options.indices.contains(question.correctIndex), question.id)
            XCTAssertFalse(question.explanation.isEmpty, question.id)
            XCTAssertFalse(question.prompt.isEmpty, question.id)
            XCTAssertFalse(question.options.contains(where: \.isEmpty), question.id)
        }
        XCTAssertEqual(Set(questions.map(\.correctIndex)), Set(0..<4))
    }

    func testAnswerKeysMatchAnatomicalConceptsAfterAnyChoiceReordering() throws {
        let expected = [
            "brain-coordination": "Cerebellum",
            "trachea-air-route": "Main bronchi",
            "left-lung-lobes": "Two",
            "right-lung-gas-exchange": "Across alveolar walls next to capillaries",
            "heart-lung-circuit": "Right ventricle",
            "liver-bile": "The liver makes bile that helps with fat digestion.",
            "stomach-mixing": "Mixing food with acid and enzymes",
            "small-intestine-absorption": "Small intestine",
            "large-intestine-name": "Its diameter is wider than the small intestine's.",
            "left-kidney-nephron": "A microscopic kidney unit that helps form urine",
            "right-kidney-position": "The liver occupies space above it.",
            "bladder-route": "Kidney → ureter → bladder → urethra",
            "patient-left": "On your right",
            "heart-body-circuit": "Left ventricle",
            "intestine-surface-area": "They increase surface area for absorption."
        ]
        XCTAssertEqual(Set(expected.keys), Set(AnatomyCatalog.questions.map(\.id)))
        for question in AnatomyCatalog.questions {
            let answer = try XCTUnwrap(expected[question.id])
            XCTAssertTrue(question.options.indices.contains(question.correctIndex))
            guard question.options.indices.contains(question.correctIndex) else { continue }
            XCTAssertEqual(question.options[question.correctIndex], answer, question.id)
        }
    }
}
