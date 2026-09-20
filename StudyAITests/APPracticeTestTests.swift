import XCTest
@testable import StudyAI

final class APPracticeTestTests: XCTestCase {
    private var example: APPracticeTest {
        APPracticeTest(id: "example", title: "A test", courseID: "ap-biology", summary: "Practice", questions: [
            APTestQuestion(id: "one", unitNumber: 1, prompt: "First?", options: ["A", "B", "C", "D"], correctOptionIndex: 1, explanation: "B is correct."),
            APTestQuestion(id: "two", unitNumber: 2, prompt: "Second?", options: ["A", "B", "C", "D"], correctOptionIndex: 3, explanation: "D is correct."),
            APTestQuestion(id: "three", unitNumber: 3, prompt: "Third?", options: ["A", "B", "C", "D"], correctOptionIndex: 0, explanation: "A is correct.")
        ])
    }

    func testCatalogProvidesTwoCompleteFiveQuestionTestsPerSupportedCourse() throws {
        let tests = APPracticeTestCatalog.tests
        XCTAssertEqual(tests.count, 6)
        XCTAssertEqual(Set(tests.map(\.id)).count, tests.count)
        XCTAssertEqual(Set(tests.map(\.courseID)), Set(APStudyCatalog.courses.map(\.id)))
        XCTAssertTrue(APPracticeTestCatalog.tests(forCourseID: "unknown").isEmpty)
        for course in APStudyCatalog.courses {
            let courseTests = APPracticeTestCatalog.tests(forCourseID: course.id)
            XCTAssertEqual(courseTests.count, 2)
            XCTAssertTrue(courseTests.allSatisfy { $0.courseID == course.id })
        }
        let allQuestions = tests.flatMap(\.questions)
        XCTAssertEqual(allQuestions.count, 30)
        XCTAssertEqual(Set(allQuestions.map(\.id)).count, 30)
        XCTAssertEqual(Set(allQuestions.map(\.prompt)).count, 30)
        let flashcardPrompts = Set(APStudyCatalog.courses.flatMap(\.starterCards).map(\.question))
        XCTAssertTrue(flashcardPrompts.isDisjoint(with: allQuestions.map(\.prompt)))
        for test in tests {
            let course = try XCTUnwrap(APStudyCatalog.course(id: test.courseID))
            let validUnits = Set(course.units.map(\.number))
            XCTAssertFalse(test.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(test.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertEqual(test.questions.count, 5)
            for question in test.questions {
                XCTAssertTrue(question.id.hasPrefix(test.courseID + "-"))
                XCTAssertTrue(validUnits.contains(question.unitNumber))
                XCTAssertEqual(question.options.count, 4)
                XCTAssertEqual(Set(question.options).count, 4)
                XCTAssertTrue(question.options.indices.contains(question.correctOptionIndex))
                for text in [question.id, question.prompt, question.explanation] + question.options {
                    XCTAssertFalse(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    func testSingleQuestionChatKeepsOriginalNumberAndOptionLetters() {
        let test = example
        let context = StudyMaterialContext.testReview(test: test, questions: [test.questions[2]], selectedAnswers: ["three": 2])
        XCTAssertTrue(context.body.contains("Question 3 — Unit 3"))
        XCTAssertTrue(context.body.contains("Student's answer: C. C"))
        XCTAssertTrue(context.body.contains("Correct answer: A. A"))
        XCTAssertFalse(context.body.contains("First?"))
        XCTAssertFalse(context.body.contains("Second?"))
    }

    func testCalculusABCatalogExcludesBCOnlyDifferentialEquationTopics() throws {
        // College Board CED topics 7.5 and 7.9 are BC-only. The AB replacements
        // exercise slope fields (7.3–7.4) and particular solutions (7.7).
        let questions = APPracticeTestCatalog.tests(forCourseID: "ap-calculus-ab").flatMap(\.questions)
        let content = questions.flatMap { [$0.prompt, $0.explanation] + $0.options }.joined(separator: " ").lowercased()
        XCTAssertFalse(content.contains("euler"))
        XCTAssertFalse(content.contains("logistic"))
        let slopeField = try XCTUnwrap(questions.first { $0.id == "ap-calculus-ab-test-slope-field" })
        XCTAssertEqual(slopeField.unitNumber, 7)
        XCTAssertEqual(slopeField.options[slopeField.correctOptionIndex],
                       "Segments are horizontal along y = x, and the solution is decreasing at (0, 1).")
        XCTAssertTrue(APStudyCatalog.calculusAB.generatorContext.contains("Exclude BC-only topics, including Euler’s method, logistic"))
    }

    func testParticularSolutionHasOnlyOneOptionMeetingInitialValueAndEquation() throws {
        let question = try XCTUnwrap(APPracticeTestCatalog.tests(forCourseID: "ap-calculus-ab")
            .flatMap(\.questions).first { $0.id == "ap-calculus-ab-test-particular-solution" })
        let functions: [String: (Double) -> Double] = [
            "y = 3e^(2x)": { 3 * exp(2 * $0) },
            "y = e^(x²) + 2": { exp($0 * $0) + 2 },
            "y = 3e^(x²)": { 3 * exp($0 * $0) },
            "y = 3 + x²": { 3 + $0 * $0 }
        ]
        var satisfyingIndices: [Int] = []
        for (index, option) in question.options.enumerated() {
            let function = try XCTUnwrap(functions[option])
            XCTAssertEqual(function(0), 3, accuracy: 0.000_001)
            // Independently estimate derivatives away from the initial point;
            // matching y(0) alone does not distinguish these four choices.
            let satisfiesEquation = [-1.0, -0.5, 0.5, 1.0].allSatisfy { x in
                let step = 0.000_01
                let derivative = (function(x + step) - function(x - step)) / (2 * step)
                return abs(derivative - 2 * x * function(x)) < 0.000_001
            }
            if satisfiesEquation { satisfyingIndices.append(index) }
        }
        XCTAssertEqual(satisfyingIndices, [question.correctOptionIndex])
    }

    func testResultsStayHiddenUntilExplicitSubmission() {
        var session = APTestSession(test: example)
        session.select(optionIndex: 1, forQuestionID: "one")
        session.select(optionIndex: 3, forQuestionID: "two")
        session.select(optionIndex: 0, forQuestionID: "three")
        XCTAssertEqual(session.answeredCount, 3)
        XCTAssertEqual(session.unansweredCount, 0)
        XCTAssertFalse(session.isSubmitted)
        XCTAssertNil(session.score)
        XCTAssertNil(session.isCorrect(questionID: "one"))
        XCTAssertTrue(session.missedQuestions.isEmpty)

        XCTAssertTrue(session.submit())

        XCTAssertTrue(session.isSubmitted)
        XCTAssertEqual(session.score, 3)
        XCTAssertEqual(session.isCorrect(questionID: "one"), true)
        XCTAssertTrue(session.missedQuestions.isEmpty)
    }

    func testWrongAndUnansweredQuestionsAreBothCountedAsMissed() {
        var session = APTestSession(test: example)
        session.select(optionIndex: 1, forQuestionID: "one")
        session.select(optionIndex: 0, forQuestionID: "two")
        XCTAssertEqual(session.answeredCount, 2)
        XCTAssertEqual(session.unansweredCount, 1)

        session.submit()

        XCTAssertEqual(session.score, 1)
        XCTAssertEqual(session.missedQuestions.map(\.id), ["two", "three"])
        XCTAssertEqual(session.isCorrect(questionID: "two"), false)
        XCTAssertEqual(session.isCorrect(questionID: "three"), false)
        XCTAssertNil(session.isCorrect(questionID: "unknown"))
        XCTAssertEqual((session.score ?? 0) + session.missedQuestions.count, session.questions.count)
    }

    func testAnswerChangesDoNotDoubleCountAndInvalidSelectionsAreIgnored() {
        var session = APTestSession(test: example)
        session.select(optionIndex: 0, forQuestionID: "one")
        session.select(optionIndex: 1, forQuestionID: "one")
        session.select(optionIndex: -1, forQuestionID: "one")
        session.select(optionIndex: 4, forQuestionID: "one")
        session.select(optionIndex: 1, forQuestionID: "missing")

        XCTAssertEqual(session.answeredCount, 1)
        XCTAssertEqual(session.unansweredCount, 2)
        XCTAssertEqual(session.selectedAnswers, ["one": 1])
        session.submit()
        XCTAssertEqual(session.score, 1)
    }

    func testSubmissionFreezesAnswersAndCannotBeSubmittedTwice() {
        var session = APTestSession(test: example)
        session.select(optionIndex: 1, forQuestionID: "one")
        XCTAssertTrue(session.submit())
        let submittedAnswers = session.selectedAnswers

        session.select(optionIndex: 0, forQuestionID: "one")
        session.select(optionIndex: 3, forQuestionID: "two")

        XCTAssertFalse(session.submit())
        XCTAssertEqual(session.selectedAnswers, submittedAnswers)
        XCTAssertEqual(session.score, 1)
        XCTAssertEqual(session.unansweredCount, 2)
    }

    func testNavigationKeepsAnswersAndIgnoresOutOfRangeIndices() {
        var session = APTestSession(test: example)
        XCTAssertEqual(session.currentQuestion?.id, "one")
        session.select(optionIndex: 1, forQuestionID: "one")
        session.go(to: 2)
        XCTAssertEqual(session.currentQuestion?.id, "three")
        session.go(to: 3)
        session.go(to: -1)
        XCTAssertEqual(session.currentIndex, 2)
        session.go(to: 0)
        XCTAssertEqual(session.currentQuestion?.id, "one")
        XCTAssertEqual(session.selectedAnswers["one"], 1)
        // Submitted questions remain navigable for reviewing explanations.
        session.submit()
        session.go(to: 1)
        XCTAssertEqual(session.currentQuestion?.id, "two")
    }

    func testRetakingMissedStartsAFreshRoundAndResetRestoresTheWholeTest() {
        var session = APTestSession(test: example)
        session.select(optionIndex: 1, forQuestionID: "one")
        session.select(optionIndex: 0, forQuestionID: "two")
        XCTAssertFalse(session.retakeMissed())
        XCTAssertEqual(session.questions.count, 3)
        session.submit()

        XCTAssertTrue(session.retakeMissed())
        XCTAssertEqual(session.questions.map(\.id), ["two", "three"])
        XCTAssertEqual(session.currentIndex, 0)
        XCTAssertFalse(session.isSubmitted)
        XCTAssertNil(session.score)
        XCTAssertTrue(session.selectedAnswers.isEmpty)
        XCTAssertEqual(session.unansweredCount, 2)
        session.select(optionIndex: 3, forQuestionID: "two")
        session.select(optionIndex: 0, forQuestionID: "three")
        session.submit()
        XCTAssertEqual(session.score, 2)
        XCTAssertFalse(session.retakeMissed(), "A perfect round must not become an empty round.")
        XCTAssertTrue(session.isSubmitted)

        session.reset()

        XCTAssertEqual(session.questions, example.questions)
        XCTAssertEqual(session.currentQuestion?.id, "one")
        XCTAssertFalse(session.isSubmitted)
        XCTAssertNil(session.score)
        XCTAssertTrue(session.selectedAnswers.isEmpty)
        XCTAssertTrue(session.missedQuestions.isEmpty)
        XCTAssertEqual(session.unansweredCount, 3)
    }

    func testEmptyTestCannotSubmitOrCreateInvalidNavigation() {
        let empty = APPracticeTest(id: "empty", title: "Empty", courseID: "ap-biology", summary: "No questions", questions: [])
        var session = APTestSession(test: empty)
        session.select(optionIndex: 0, forQuestionID: "missing")
        session.go(to: 1)
        XCTAssertFalse(session.submit())
        XCTAssertFalse(session.retakeMissed())
        session.reset()
        XCTAssertNil(session.currentQuestion)
        XCTAssertNil(session.score)
        XCTAssertEqual(session.currentIndex, 0)
        XCTAssertEqual(session.answeredCount, 0)
        XCTAssertEqual(session.unansweredCount, 0)
        XCTAssertTrue(session.missedQuestions.isEmpty)
        XCTAssertFalse(session.isSubmitted)
    }
}
