import XCTest

final class StudyAIUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func screenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tap(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        for _ in 0..<5 {
            if element.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
        element.tap()
    }

    func testSampleSessionCompletesAndRetriesMissedCards() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["trySample"].waitForExistence(timeout: 15))
        screenshot(app, name: "Welcome")
        tap(app.buttons["trySample"], in: app)
        XCTAssertTrue(app.buttons["practice.card"].waitForExistence(timeout: 10))
        screenshot(app, name: "Biology flashcard")
        for index in 0..<8 {
            // Card itself supports revealing, including when the bottom control is below the fold.
            tap(app.buttons["practice.card"], in: app)
            let rating = index == 0 ? "practice.reviewAgain" : "practice.gotIt"
            tap(app.buttons[rating], in: app)
        }
        XCTAssertTrue(app.buttons["practice.retryMissed"].waitForExistence(timeout: 10))
        screenshot(app, name: "Round completed")
        tap(app.buttons["practice.retryMissed"], in: app)
        XCTAssertTrue(app.staticTexts["Card 1 of 1"].waitForExistence(timeout: 5))
        tap(app.buttons["practice.card"], in: app)
        tap(app.buttons["practice.gotIt"], in: app)
        XCTAssertTrue(app.buttons["practice.restart"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["practice.retryMissed"].exists)
        tap(app.buttons["practice.done"], in: app)
        XCTAssertTrue(app.buttons["trySample"].waitForExistence(timeout: 10))
    }

    func testStudySetupPassesTopicIntoGenerator() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-study-shell"]
        app.launch()
        let topic = app.textFields["studyTopic"]
        XCTAssertTrue(topic.waitForExistence(timeout: 15))
        screenshot(app, name: "Study home")
        topic.tap()
        topic.typeText("Quadratic equations\n")
        tap(app.buttons["createStudyMaterial"], in: app)
        XCTAssertTrue(app.textFields.matching(NSPredicate(format: "value == %@", "Quadratic equations")).firstMatch.waitForExistence(timeout: 10))
        screenshot(app, name: "Generator with topic")
        // Preview mode never authenticates, generates material, or writes to production.
    }

    func testSignInRejectsEmptyCredentials() {
        let app = XCUIApplication()
        app.launch()
        tap(app.buttons["signInLink"], in: app)
        tap(app.buttons["Sign In"].firstMatch, in: app)
        XCTAssertTrue(app.staticTexts["Please enter email and password."].waitForExistence(timeout: 5))
    }

    func testSampleAtAccessibilityTextSize() {
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        tap(app.buttons["trySample"], in: app)
        XCTAssertTrue(app.buttons["practice.card"].waitForExistence(timeout: 10))
        tap(app.buttons["practice.card"], in: app)
        tap(app.buttons["practice.gotIt"], in: app)
        tap(app.buttons["practice.close"], in: app)
        XCTAssertTrue(app.buttons["trySample"].waitForExistence(timeout: 10))
    }
}
