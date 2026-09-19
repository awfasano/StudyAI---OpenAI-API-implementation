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
