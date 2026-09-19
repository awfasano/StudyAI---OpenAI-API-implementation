import XCTest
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
}
