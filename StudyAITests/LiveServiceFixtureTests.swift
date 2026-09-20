import XCTest
import UIKit
@testable import StudyAI

/// Opt-in provider fixtures use the exact native builders and parsers. Normal
/// tests stay offline; no API key or student material is ever embedded here.
@MainActor final class LiveServiceFixtureTests: XCTestCase {
    private let notes = """
    Enzymes are biological catalysts that lower activation energy. They do not change the overall free-energy difference or equilibrium of a reaction. The active site binds substrates. Induced fit describes changes in enzyme shape associated with substrate binding. Enzymes are not consumed by the reactions they catalyze.

    At low substrate concentration, adding substrate usually increases reaction rate. At high substrate concentration, active sites become saturated and the rate approaches a maximum. Adding enzyme can increase this maximum if substrate is available. A competitive inhibitor competes for the active site; increasing substrate concentration can reduce its effect. An allosteric regulator binds at a different site and changes enzyme activity.

    Temperature affects molecular motion and enzyme structure. Moderate warming may speed reactions; sufficiently high temperature can disrupt structure and reduce catalysis. A change in pH can alter charges and interactions that maintain an active site. Different enzymes work best under different conditions. Denaturation changes a protein's structure and can reduce its function.

    A membrane consists primarily of a phospholipid bilayer with proteins. Phospholipids have hydrophilic heads and hydrophobic tails. Small nonpolar molecules can cross the bilayer more readily than ions. Diffusion moves particles down their concentration gradient. Facilitated diffusion uses membrane proteins and does not directly require cellular energy. Active transport uses energy to move substances against an electrochemical gradient.

    Osmosis is the net movement of water across a selectively permeable membrane. A cell placed in a hypotonic solution may gain water. A cell in a hypertonic solution may lose water. At isotonic conditions there is no net change in cell volume due to water movement. Plant cell walls help resist excessive expansion when water enters. Membrane transport helps cells maintain internal conditions.

    In an enzyme experiment the independent variable is the factor deliberately changed, such as temperature. The dependent variable could be the initial reaction rate. Keep enzyme concentration, substrate concentration, pH, and measurement method constant when testing temperature. An otherwise matched reaction without enzyme measures a baseline. Repeated trials help estimate variability. A measured difference without repeats or uncertainty estimates does not establish statistical significance.
    """
    private let answer = "The rate falls from 9 to 1 units per minute. Heat may change the active site. A reaction without enzyme provides a baseline."

    func testNativeProviderFixtureContracts() throws {
        let selection = SourceStudySelection(subject: "Science", field: "Biology", courseID: "ap-biology")
        var draft = StudySourceDraft()
        draft.text = notes
        draft.questionCount = 20
        let source = try SourceStudyRequest.build(draft: draft, selection: selection)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1000, height: 1100), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1000, height: 1100))
            ("BIOLOGY CLASS NOTES\n\n" + notes.components(separatedBy: "\n\n")[0] + "\n\n" + notes.components(separatedBy: "\n\n")[1] as NSString)
                .draw(in: CGRect(x: 45, y: 45, width: 910, height: 1010), withAttributes: [.font: UIFont.systemFont(ofSize: 30), .foregroundColor: UIColor.black])
        }
        var photoDraft = StudySourceDraft()
        photoDraft.questionCount = 5
        photoDraft.images = [StudySourceImage(jpegData: try XCTUnwrap(image.jpegData(compressionQuality: 0.85)), pixelWidth: 1000, pixelHeight: 1100, displayName: "Synthetic class notes")]
        let photo = try SourceStudyRequest.build(draft: photoDraft, selection: selection)
        let prompt = FreeResponseCatalog.prompts[0]
        let coach = try FreeResponseRequest.build(prompt: prompt, answer: answer)
        let chat = try MaterialChatRequest.build(context: StudyMaterialContext(id: "synthetic-notes", title: "Enzyme notes", body: notes, sourceLabel: "Synthetic class notes"), history: [], question: "Why could adding substrate help with a competitive inhibitor, and when would adding substrate stop increasing the rate?")
        let fixtures: [[String: Any]] = [
            ["id": "text20", "payload": source.payload], ["id": "photo5", "payload": photo.payload],
            ["id": "coach", "payload": coach.payload], ["id": "chat", "payload": chat.payload]
        ]
        for fixture in fixtures {
            let payload = try XCTUnwrap(fixture["payload"] as? [String: Any])
            let expectedModel = fixture["id"] as? String == "chat" ? "gpt-4.1-mini" : "gpt-5.4-mini"
            XCTAssertEqual(payload["model"] as? String, expectedModel)
            XCTAssertLessThanOrEqual(try XCTUnwrap(payload["max_tokens"] as? Int), 10_000)
            XCTAssertNotNil(UUID(uuidString: try XCTUnwrap(payload["requestID"] as? String)))
        }
        let data = try JSONSerialization.data(withJSONObject: fixtures, options: [.sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "Synthetic live provider request fixtures"
        attachment.lifetime = .keepAlways
        add(attachment)
        if let path = ProcessInfo.processInfo.environment["STUDYAI_LIVE_FIXTURE_EXPORT_PATH"] {
            try data.write(to: URL(fileURLWithPath: path), options: .atomic)
        }
        if let path = ProcessInfo.processInfo.environment["STUDYAI_LIVE_RESPONSES_PATH"] {
            let results = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as? [String: [String: Any]])
            let textSet = try SourceStudyParser.parse(try XCTUnwrap(results["text20"]), selection: selection, expectedQuestionCount: 20, sourceEvidence: source.sourceEvidence)
            XCTAssertEqual(textSet.questions.count, 20)
            XCTAssertEqual(Set(textSet.questions.map(\.prompt)).count, 20)
            let photoSet = try SourceStudyParser.parse(try XCTUnwrap(results["photo5"]), selection: selection, expectedQuestionCount: 5, sourceEvidence: photo.sourceEvidence)
            XCTAssertEqual(photoSet.questions.count, 5)
            let feedback = try FreeResponseParser.parse(try XCTUnwrap(results["coach"]), prompt: prompt, answer: answer)
            XCTAssertEqual(feedback.criteria.count, prompt.criteria.count)
            let reply = try StudyAIResponse.content(from: XCTUnwrap(results["chat"]))
            XCTAssertFalse(reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertLessThanOrEqual(reply.count, MaterialChatLimits.assistantCharacters)
        }
    }
}
