import XCTest
@testable import StudyAI

final class ReviewPrompterTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let n = "ReviewPrompterTests-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: n)!
        d.removePersistentDomain(forName: n)
        return d
    }

    func testRequiresSecondGoodRound() {
        let p = ReviewPrompter(defaults: defaults(), appVersion: "3.1")
        XCTAssertFalse(p.recordRoundAndShouldPrompt(score: 9, total: 10))
        XCTAssertTrue(p.recordRoundAndShouldPrompt(score: 8, total: 10))
    }

    func testPoorScoreNeverCountsOrPrompts() {
        let p = ReviewPrompter(defaults: defaults(), appVersion: "3.1")
        XCTAssertFalse(p.recordRoundAndShouldPrompt(score: 2, total: 10))
        XCTAssertFalse(p.recordRoundAndShouldPrompt(score: nil, total: 10))
        XCTAssertFalse(p.recordRoundAndShouldPrompt(score: 9, total: 10))
    }

    func testOncePerVersionAndSpacing() {
        let d = defaults()
        var date = Date(timeIntervalSince1970: 2_000_000)
        let a = ReviewPrompter(defaults: d, appVersion: "3.1", now: { date })
        _ = a.recordRoundAndShouldPrompt(score: 9, total: 10)
        XCTAssertTrue(a.recordRoundAndShouldPrompt(score: 9, total: 10))
        XCTAssertFalse(a.recordRoundAndShouldPrompt(score: 9, total: 10))
        date = date.addingTimeInterval(20 * 24 * 3600)
        XCTAssertFalse(ReviewPrompter(defaults: d, appVersion: "3.2", now: { date }).recordRoundAndShouldPrompt(score: 9, total: 10))
        date = date.addingTimeInterval(121 * 24 * 3600)
        XCTAssertTrue(ReviewPrompter(defaults: d, appVersion: "3.2", now: { date }).recordRoundAndShouldPrompt(score: 9, total: 10))
    }
}
