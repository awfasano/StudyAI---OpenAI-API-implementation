import XCTest
@testable import StudyAI

final class SourceEvidenceTests: XCTestCase {
    private let selection = SourceStudySelection(subject: "Science", field: "Biology")
    private let privateSentence = "Mitochondria convert energy from food into ATP for cellular work."

    func testSourceInventoryKeepsParagraphAndPDFPageLocationsWithoutSendingFilenames() throws {
        var draft = StudySourceDraft(text: "First pasted paragraph.\n\nSecond pasted paragraph.")
        draft.documents = [StudySourceText(displayName: "private-name.pdf", text: privateSentence + "\n\nMembranes regulate transport.", pageNumber: 7)]
        let request = try SourceStudyRequest.build(draft: draft, selection: selection)
        XCTAssertEqual(request.sourceEvidence.map(\.id), ["text-0-p-1", "text-0-p-2", "text-1-p-1", "text-1-p-2"])
        XCTAssertEqual(request.sourceEvidence[2].location.label, "Document 1, page 7, paragraph 1")
        XCTAssertEqual(request.sourceEvidence[2].text, privateSentence)
        XCTAssertFalse(String(describing: request.payload).contains("private-name.pdf"))
        XCTAssertEqual(draft.documents.first?.displayName, "private-name.pdf")
    }

    func testParserValidatesQuotedParagraphAndStoresOnlyLocationMetadata() throws {
        let evidence = try SourceEvidenceArchive.items(for: StudySourceDraft(text: privateSentence))
        let result = try SourceStudyParser.parse(response(reference: ["id": "text-0-p-1", "quote": privateSentence]), selection: selection, expectedQuestionCount: 5, sourceEvidence: evidence)
        XCTAssertEqual(result.questions[0].sourceReferences, [StudySourceReference(id: "text-0-p-1")])
        XCTAssertEqual(result.flashcards[0].sourceReferences, [StudySourceReference(id: "text-0-p-1")])
        let encoded = try result.encodedDocument()
        XCTAssertFalse(encoded.contains(privateSentence))
        XCTAssertFalse(encoded.contains("\"quote\""))
        XCTAssertFalse(encoded.contains("jpegData"))
        XCTAssertEqual(try ImportedStudySet.decodeSavedDocument(encoded), result)
    }

    func testInventedLocationsWrongParagraphsAndUnmatchedQuotesAreRejected() throws {
        let evidence = try SourceEvidenceArchive.items(for: StudySourceDraft(text: privateSentence + "\n\nMembranes regulate transport."))
        for reference in [
            ["id": "text-0-p-999", "quote": privateSentence],
            ["id": "text-0-p-2", "quote": privateSentence],
            ["id": "text-0-p-1", "quote": "Cells never need any energy."],
            ["id": "text-0-p-1", "quote": "ATP"],
            ["id": "text-0-p-1"]
        ] {
            XCTAssertThrowsError(try SourceStudyParser.parse(response(reference: reference), selection: selection, expectedQuestionCount: 5, sourceEvidence: evidence))
        }
        XCTAssertThrowsError(try SourceStudyParser.parse(response(reference: ["id": "text-0-p-1", "quote": privateSentence]), selection: selection, expectedQuestionCount: 5))
    }

    func testFreshGenerationRequiresNonemptyReferencesButLegacyDecodeDoesNot() throws {
        let evidence = try SourceEvidenceArchive.items(for: StudySourceDraft(text: privateSentence))
        XCTAssertThrowsError(try SourceStudyParser.parse(response(reference: nil), selection: selection, expectedQuestionCount: 5, sourceEvidence: evidence))
        XCTAssertThrowsError(try SourceEvidenceArchive.validate([], against: evidence))
    }

    func testImageLinksRequireExistingImageAndCannotClaimVerifiedTranscription() throws {
        let image = StudySourceImage(jpegData: Data([1, 2]), pixelWidth: 1, pixelHeight: 1, displayName: "Local fixture")
        let items = try SourceEvidenceArchive.items(for: StudySourceDraft(images: [image]))
        XCTAssertEqual(try SourceEvidenceArchive.validate([StudySourceReference(id: "image-1")], against: items), [StudySourceReference(id: "image-1")])
        XCTAssertThrowsError(try SourceEvidenceArchive.validate([StudySourceReference(id: "image-2")], against: items))
        XCTAssertThrowsError(try SourceEvidenceArchive.validate([StudySourceReference(id: "image-1", quote: "Made-up transcription")], against: items))
        XCTAssertThrowsError(try SourceEvidenceArchive.validate([StudySourceReference(id: "image-1"), StudySourceReference(id: "image-1")], against: items))
    }

    func testOldSavedSetsWithoutAnyEvidenceOrPrepFieldsStillDecode() throws {
        let set = try SourceStudyParser.parse(response(reference: nil), selection: selection, expectedQuestionCount: 5)
        let encoded = try set.encodedDocument()
        let restored = try ImportedStudySet.decodeSavedDocument(encoded)
        XCTAssertEqual(restored, set)
        XCTAssertEqual(restored.schemaVersion, 1)
        XCTAssertNil(restored.sourceIndex)
        XCTAssertNil(restored.testPrepPlan)
        XCTAssertNil(restored.questions.first?.sourceReferences)
    }

    func testLocalRetentionIsOptInAccountScopedRemovableAndNeverInGeneratedSet() throws {
        XCTAssertFalse(StudySourceDraft().retainSourcesOnDevice)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let vault = SourceEvidenceVault(directory: directory)
        let id = UUID()
        let archive = SourceEvidenceArchive(studySetID: id, items: try SourceEvidenceArchive.items(for: StudySourceDraft(text: privateSentence)), ownerID: "alice")
        XCTAssertNil(vault.load(id, userID: "alice"))
        try vault.save(archive, userID: "alice")
        XCTAssertEqual(vault.load(id, userID: "alice"), archive)
        XCTAssertNil(vault.load(id, userID: "bob"))
        XCTAssertThrowsError(try vault.save(archive, userID: "bob"))
        XCTAssertThrowsError(try vault.save(archive, userID: ""))
        try vault.remove(id, userID: "alice")
        XCTAssertNil(vault.load(id, userID: "alice"))
    }

    func testCombinedMaterialsCannotBypassOverallTextAndDocumentLimits() throws {
        var draft = StudySourceDraft(text: "Study notes")
        draft.documents = [StudySourceText(displayName: "large.txt", text: String(repeating: "a", count: 12_000))]
        XCTAssertThrowsError(try SourceStudyRequest.build(draft: draft, selection: selection))
        draft.documents = (0..<13).map { StudySourceText(displayName: "\($0).txt", text: "Cells use energy.") }
        XCTAssertThrowsError(try SourceStudyRequest.build(draft: draft, selection: selection))
    }

    private func response(reference: [String: String]?) throws -> [String: Any] {
        var card: [String: Any] = ["question": "Why does a cell need energy?", "answer": "To power cellular processes."]
        var question: [String: Any] = ["prompt": "Which substance supplies cellular energy?", "options": ["ATP", "Sand", "Glass", "Air alone"], "correctOptionIndex": 0, "explanation": "ATP powers cellular work."]
        if let reference { card["sourceReferences"] = [reference]; question["sourceReferences"] = [reference] }
        let object: [String: Any] = ["title": "Cellular energy", "summary": "A guide to cellular work.", "keyPoints": ["Cells need energy.", "Energy supports work.", "Cell processes use ATP."], "flashcards": Array(repeating: card, count: 5), "questions": Array(repeating: question, count: 5)]
        return ["info": ["content": String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)]]
    }
}
