import Foundation

extension StudyMaterialContext {
    static func cards(_ cards: [StudyPracticeCard], title: String, sourceLabel: String) -> StudyMaterialContext {
        let body = cards.enumerated().map { index, card in
            "Card \(index + 1)\nQuestion: \(card.question)\nExplanation: \(card.answer)"
        }.joined(separator: "\n\n")
        return StudyMaterialContext(id: UUID().uuidString, title: title, body: body, sourceLabel: sourceLabel)
    }

    static func testReview(test: APPracticeTest, questions: [APTestQuestion], selectedAnswers: [String: Int]) -> StudyMaterialContext {
        let body = questions.enumerated().map { index, question in
            let questionNumber = (test.questions.firstIndex(where: { $0.id == question.id }) ?? index) + 1
            let unitLabel = question.unitNumber > 0 ? " — Unit \(question.unitNumber)" : ""
            let options = question.options.enumerated().map { "\(String(UnicodeScalar(65 + $0.offset)!)). \($0.element)" }.joined(separator: "\n")
            let answer = selectedAnswers[question.id].flatMap { question.options.indices.contains($0) ? "\(String(UnicodeScalar(65 + $0)!)). \(question.options[$0])" : nil } ?? "Not answered"
            return "Question \(questionNumber)\(unitLabel)\n\(question.prompt)\n\(options)\nStudent's answer: \(answer)\nCorrect answer: \(String(UnicodeScalar(65 + question.correctOptionIndex)!)). \(question.options[question.correctOptionIndex])\nExplanation: \(question.explanation)"
        }.joined(separator: "\n\n")
        return StudyMaterialContext(id: UUID().uuidString, title: test.title, body: body,
                                    sourceLabel: "\(APStudyCatalog.course(id: test.courseID)?.title ?? "Study") · completed practice test")
    }

    static func savedDocument(_ document: docInfo) -> StudyMaterialContext {
        if document.docType == "sourceStudySet", let set = try? ImportedStudySet.decodeSavedDocument(document.text) {
            return StudyMaterialContext(id: set.id.uuidString, title: set.title, body: set.studyText, sourceLabel: "My work · " + set.selection.title)
        }
        return StudyMaterialContext(id: document.id,
                             title: document.questionTopic.isEmpty ? document.field : document.questionTopic,
                             body: document.text,
                             sourceLabel: "My work · \(document.subject) · \(document.field)")
    }
}
