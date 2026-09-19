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

    private func tapAlertButton(_ label: String, in app: XCUIApplication) {
        let buttons = app.alerts.buttons.matching(NSPredicate(format: "label == %@", label))
        XCTAssertTrue(buttons.firstMatch.waitForExistence(timeout: 5))
        // iOS 26 exposes an outer wrapper and its leaf as identically labeled buttons.
        guard let leaf = buttons.allElementsBoundByIndex.last else { return XCTFail("Missing alert action") }
        leaf.tap()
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
        tap(app.buttons["All subjects"], in: app)
        let topic = app.textFields["studyTopic"]
        XCTAssertTrue(topic.waitForExistence(timeout: 15))
        screenshot(app, name: "Study home")
        topic.tap()
        topic.typeText("Quadratic equations\n")
        tap(app.buttons["createStudyMaterial"], in: app)
        XCTAssertTrue(app.textFields.matching(NSPredicate(format: "value == %@", "Quadratic equations")).firstMatch.waitForExistence(timeout: 10))
        screenshot(app, name: "Generator with topic")
        tap(app.buttons["Ask Carlisle"], in: app)
        XCTAssertTrue(app.staticTexts["chat.materialTitle"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["chat.materialTitle"].label, "Quadratic equations")
        XCTAssertFalse(app.buttons["chat.send"].isEnabled)
        tap(app.buttons["chat.close"], in: app)
        // Preview mode never authenticates, generates material, or writes to production.
    }

    func testSignInRejectsEmptyCredentials() {
        let app = XCUIApplication()
        app.launch()
        tap(app.buttons["signInLink"], in: app)
        tap(app.buttons["Sign In"].firstMatch, in: app)
        XCTAssertTrue(app.staticTexts["Please enter email and password."].waitForExistence(timeout: 5))
    }

    func testAPStudyRoutesCourseAndTopicIntoGenerator() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-study-shell"]
        app.launch()
        let topic = app.textFields["ap.topic"]
        XCTAssertTrue(topic.waitForExistence(timeout: 15))
        screenshot(app, name: "AP study home")
        // Move a short distance without flinging past the form into the unit list.
        let scroll = app.scrollViews.firstMatch
        scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            .press(forDuration: 0.1, thenDragTo: scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)), withVelocity: .slow, thenHoldForDuration: 0.2)
        tap(topic, in: app)
        topic.typeText("Enzyme experiments\n")
        tap(app.buttons["ap.generate"], in: app)
        XCTAssertTrue(app.textFields.matching(NSPredicate(format: "value == %@", "Enzyme experiments")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["AP Bio • Fast mode"].exists || app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "AP Bio")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["10 Recall Questions"].exists)
        let formats = app.collectionViews["generator.formats"]
        XCTAssertEqual(formats.value as? String, "10 Recall Questions")
        let twenty = app.staticTexts["20 Recall Questions"]
        for _ in 0..<4 {
            if twenty.exists && twenty.isHittable { break }
            // Move one card at a time; a fling can skip the middle formats.
            formats.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
                .press(forDuration: 0.1, thenDragTo: formats.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        tap(twenty, in: app)
        XCTAssertEqual(formats.value as? String, "20 Recall Questions")
        screenshot(app, name: "AP generator")
    }

    func testAPLibrarySearchAndOfflinePracticeWithoutSignIn() {
        let app = XCUIApplication()
        app.launch()
        tap(app.buttons["exploreAPLibrary"], in: app)
        let search = app.textFields["library.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        screenshot(app, name: "AP starter library")
        search.tap()
        search.typeText("Calculus\n")
        XCTAssertTrue(app.buttons["library.ap-calculus-ab"].exists)
        XCTAssertFalse(app.buttons["library.ap-biology"].exists)
        tap(app.buttons["library.ap-calculus-ab"], in: app)
        tap(app.buttons["library.practice"], in: app)
        XCTAssertTrue(app.buttons["practice.card"].waitForExistence(timeout: 10))
        screenshot(app, name: "AP Calculus practice")
        tap(app.buttons["practice.card"], in: app)
        tap(app.buttons["practice.gotIt"], in: app)
        XCTAssertTrue(app.staticTexts["Card 2 of 8"].waitForExistence(timeout: 5))
    }

    func testClassmateLibraryRequiresSignInAndPreservesMyWork() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-study-shell"]
        app.launch()
        tap(app.buttons["Library"], in: app)
        tap(app.buttons["Classmates"], in: app)
        XCTAssertTrue(app.staticTexts["Bring your classmates."].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["shared.create"].exists)
        screenshot(app, name: "Classmate library sign in")
        tap(app.buttons["My work"], in: app)
        XCTAssertTrue(app.staticTexts["Past Questions"].waitForExistence(timeout: 10))
    }

    func testPremadeTestScoresOnlyAfterSubmittingAndRetriesMissedQuestions() {
        let app = XCUIApplication()
        app.launch()
        tap(app.buttons["exploreAPLibrary"], in: app)
        tap(app.buttons["library.browseTests"], in: app)
        XCTAssertTrue(app.buttons["tests.ap-biology-cells-check"].waitForExistence(timeout: 10))
        screenshot(app, name: "AP ready-made tests")
        tap(app.buttons["tests.ap-biology-cells-check"], in: app)
        XCTAssertTrue(app.staticTexts["test.question"].waitForExistence(timeout: 10))
        screenshot(app, name: "AP test question")
        // Answer the first two correctly, one incorrectly, and leave two blank.
        let answers: [Int?] = [1, 2, 1, nil, nil]
        for index in 0..<5 {
            if let answer = answers[index] { tap(app.buttons["test.option.\(answer)"], in: app) }
            XCTAssertFalse(app.staticTexts["test.score"].exists)
            XCTAssertFalse(app.buttons["test.chatResults"].exists)
            tap(app.buttons[index == 4 ? "test.submit" : "test.next"], in: app)
        }
        XCTAssertTrue(app.alerts["Submit this round?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["2 unanswered questions will count as missed. You can review them afterward."].exists)
        tapAlertButton("Submit answers", in: app)
        XCTAssertTrue(app.staticTexts["test.score"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["test.score"].label, "2 / 5")
        screenshot(app, name: "AP test results")
        tap(app.buttons["test.chatResults"], in: app)
        XCTAssertTrue(app.staticTexts["chat.materialTitle"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["chat.materialTitle"].label, "Cells in action")
        XCTAssertFalse(app.buttons["chat.send"].isEnabled)
        tap(app.buttons["chat.viewMaterial"], in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Student's answer: Not answered")).firstMatch.waitForExistence(timeout: 5))
        tap(app.navigationBars["Attached material"].buttons["Done"], in: app)
        tap(app.buttons["chat.close"], in: app)
        tap(app.buttons["test.retryMissed"], in: app)
        XCTAssertTrue(app.staticTexts["test.progress"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["test.progress"].label, "QUESTION 1 OF 3")
        XCTAssertTrue(app.staticTexts["test.question"].label.contains("electron transport"))
        XCTAssertFalse(app.staticTexts["test.score"].exists)
    }

    func testDeckChatShowsAttachedMaterialAndRequiresSignIn() {
        let app = XCUIApplication()
        app.launch()
        tap(app.buttons["exploreAPLibrary"], in: app)
        tap(app.buttons["library.ap-biology"], in: app)
        tap(app.buttons["library.chat"], in: app)
        XCTAssertTrue(app.staticTexts["chat.materialTitle"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["chat.materialTitle"].label, "AP Biology")
        XCTAssertFalse(app.buttons["chat.send"].isEnabled)
        XCTAssertTrue(app.buttons["chat.signIn"].exists)
        screenshot(app, name: "Material chat sign in")
        tap(app.buttons["chat.viewMaterial"], in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Card 1\nQuestion:")).firstMatch.waitForExistence(timeout: 5))
        screenshot(app, name: "Attached AP study material")
        tap(app.navigationBars["Attached material"].buttons["Done"], in: app)
        tap(app.buttons["chat.signIn"], in: app)
        XCTAssertTrue(app.buttons["Sign In"].waitForExistence(timeout: 5))
        tap(app.navigationBars.buttons["Cancel"], in: app)
        tap(app.buttons["chat.close"], in: app)
        XCTAssertTrue(app.buttons["library.practice"].waitForExistence(timeout: 5))
    }

    func testMaterialChatCanRetryAndContinueWithLocalPreviewClient() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-material-chat"]
        app.launch()
        let composer = app.textViews["chat.composer"]
        XCTAssertTrue(composer.waitForExistence(timeout: 10))
        screenshot(app, name: "Material chat introduction local preview")
        composer.tap()
        composer.typeText("Why does water move toward sucrose?")
        XCTAssertEqual(composer.value as? String, "Why does water move toward sucrose?")
        XCTAssertTrue(app.buttons["chat.send"].isEnabled)
        tap(app.buttons["chat.send"], in: app)
        screenshot(app, name: "Material chat after send local preview")
        XCTAssertTrue(app.buttons["chat.retry"].waitForExistence(timeout: 10))
        XCTAssertEqual(composer.value as? String, "Why does water move toward sucrose?")
        XCTAssertFalse(app.otherElements["chat.assistantMessage"].exists)
        tap(app.buttons["chat.retry"], in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Local preview reply:")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(composer.value as? String, "")
        screenshot(app, name: "Material chat response local preview")
        composer.tap()
        composer.typeText("Does the sucrose move too?")
        tap(app.buttons["chat.send"], in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Local preview follow-up:")).firstMatch.waitForExistence(timeout: 10))
        tap(app.buttons["Start a new chat"], in: app)
        tapAlertButton("Clear conversation", in: app)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Local preview follow-up:")).firstMatch.exists)
        XCTAssertEqual(app.staticTexts["chat.materialTitle"].label, "Water potential")
    }

    func testSourceNotesCreateSavePracticeAndChatUsingLocalPreview() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-source-study"]
        app.launch()
        let notes = app.textViews["source.text"]
        XCTAssertTrue(notes.waitForExistence(timeout: 10))
        screenshot(app, name: "Bring your notes")
        tap(notes, in: app)
        notes.typeText("Active recall means retrieving an idea before checking notes. Spaced practice spreads review across several days. Mistakes show what to review next.")
        let keyboardDone = app.buttons["Done typing"].firstMatch
        XCTAssertTrue(keyboardDone.waitForExistence(timeout: 5))
        keyboardDone.tap()
        tap(app.buttons["source.generate"], in: app)
        XCTAssertTrue(app.staticTexts["source.resultTitle"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["source.resultTitle"].label, "Turn notes into understanding")
        screenshot(app, name: "Created study set local preview")
        tap(app.buttons["source.save"], in: app)
        XCTAssertTrue(app.staticTexts["source.saved"].waitForExistence(timeout: 10))
        tap(app.buttons["source.practice"], in: app)
        XCTAssertTrue(app.buttons["practice.card"].waitForExistence(timeout: 10))
        tap(app.buttons["practice.card"], in: app)
        tap(app.buttons["practice.gotIt"], in: app)
        XCTAssertTrue(app.staticTexts["Card 2 of 5"].waitForExistence(timeout: 5))
        tap(app.buttons["practice.close"], in: app)
        tap(app.buttons["source.quiz"], in: app)
        XCTAssertTrue(app.staticTexts["test.question"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["test.question"].label, "Which action uses active recall?")
        tap(app.buttons["test.close"], in: app)
        tap(app.buttons["source.chat"], in: app)
        XCTAssertTrue(app.staticTexts["chat.materialTitle"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["chat.materialTitle"].label, "Turn notes into understanding")
        XCTAssertFalse(app.buttons["chat.send"].isEnabled)
        tap(app.buttons["chat.close"], in: app)
        tap(app.buttons["source.edit"], in: app)
        tap(app.textViews["source.text"], in: app)
        app.textViews["source.text"].typeText(" New notes to keep.")
        app.buttons["Done typing"].firstMatch.tap()
        tap(app.buttons["source.close"], in: app)
        XCTAssertTrue(app.alerts["Leave this study set?"].waitForExistence(timeout: 5))
        tapAlertButton("Keep studying", in: app)
        XCTAssertTrue((app.textViews["source.text"].value as? String)?.contains("New notes to keep.") == true)
    }

    func testSourceImportRequiresAuthenticationInNormalClient() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-study-shell"]
        app.launch()
        tap(app.buttons["ap.importSource"], in: app)
        XCTAssertTrue(app.textViews["source.text"].waitForExistence(timeout: 10))
        tap(app.textViews["source.text"], in: app)
        app.textViews["source.text"].typeText("Water moves across a selectively permeable membrane by osmosis.")
        let done = app.buttons["Done typing"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        // This preview shows the real signed-out importer; it supplies no identity.
        let generate = app.buttons["source.generate"]
        XCTAssertTrue(generate.exists)
        XCTAssertFalse(generate.isEnabled)
        XCTAssertTrue(app.buttons["source.signIn"].exists)
    }

    func testSourceCanChooseTwentyQuestionsAndPracticeBeyondFive() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-source-study"]
        app.launch()
        let notes = app.textViews["source.text"]
        tap(notes, in: app)
        notes.typeText("Retrieval practice checks what you can explain from memory. Space reviews over several days, and use mistakes to choose your next practice topic.")
        app.buttons["Done typing"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["source.selectionSummary"].label.contains("10 quiz questions"))
        tap(app.buttons["source.questionCount.20"], in: app)
        XCTAssertTrue(app.staticTexts["source.selectionSummary"].label.contains("20 quiz questions"))
        screenshot(app, name: "Choose twenty quiz questions")
        tap(app.buttons["source.generate"], in: app)
        XCTAssertTrue(app.staticTexts["source.resultCounts"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["source.resultCounts"].label.contains("5 flashcards · 20 quiz questions"))
        screenshot(app, name: "Twenty question study set local preview")
        tap(app.buttons["source.save"], in: app)
        XCTAssertTrue(app.staticTexts["source.saved"].waitForExistence(timeout: 10))
        tap(app.buttons["source.quiz"], in: app)
        XCTAssertTrue(app.staticTexts["test.progress"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["test.progress"].label, "QUESTION 1 OF 20")
        for _ in 0..<5 {
            tap(app.buttons["test.option.0"], in: app)
            tap(app.buttons["test.next"], in: app)
        }
        XCTAssertEqual(app.staticTexts["test.progress"].label, "QUESTION 6 OF 20")
        screenshot(app, name: "Practice beyond five questions")
        tap(app.buttons["test.close"], in: app)
        tapAlertButton("Leave test", in: app)
        XCTAssertTrue(app.staticTexts["source.resultCounts"].label.contains("20 quiz questions"))
    }

    func testSavedSourceStudyReopensNativePracticeAndChat() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-saved-source-study"]
        app.launch()
        XCTAssertTrue(app.staticTexts["source.resultTitle"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["source.saved"].exists)
        XCTAssertTrue(app.staticTexts["source.resultCounts"].label.contains("5 quiz questions"))
        screenshot(app, name: "Reopened source study set local preview")
        tap(app.buttons["source.practice"], in: app)
        XCTAssertTrue(app.staticTexts["Card 1 of 5"].waitForExistence(timeout: 10))
        tap(app.buttons["practice.close"], in: app)
        tap(app.buttons["document.chat"], in: app)
        XCTAssertTrue(app.staticTexts["chat.materialTitle"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["chat.materialTitle"].label, "Turn notes into understanding")
        XCTAssertFalse(app.buttons["chat.send"].isEnabled)
    }

    func testSourcePhotoPickerAttachesPicture() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-source-study"]
        app.launch()
        tap(app.buttons["source.photos"], in: app)
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 10))
        // iOS 26's remote Photos grid exposes virtual images in the complete
        // snapshot, but filtered element queries may omit them or lack hit points.
        func photoFrame(_ snapshot: XCUIElementSnapshot) -> CGRect? {
            if snapshot.identifier == "PXGGridLayout-Info", snapshot.elementType == .image { return snapshot.frame }
            for child in snapshot.children {
                if let frame = photoFrame(child) { return frame }
            }
            return nil
        }
        var selectedFrame: CGRect?
        let loaded = NSPredicate { _, _ in
            selectedFrame = (try? app.snapshot()).flatMap { photoFrame($0) }
            return selectedFrame != nil
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: loaded, object: app)], timeout: 30), .completed,
                       "Seed the simulator with StudyAIUITests/Fixtures/source-notes.png before running this test.")
        guard let frame = selectedFrame, frame.width > 0, frame.height > 0 else { return XCTFail("Missing photo frame") }
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
        let done = app.navigationBars["Photos"].buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(app.buttons["source.removeImage"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["source.photos"].label.contains("1/3"))
        screenshot(app, name: "Attached source photo local preview")
        let generate = app.buttons["source.generate"]
        XCTAssertTrue(generate.isEnabled)
        tap(generate, in: app)
        XCTAssertTrue(app.staticTexts["source.resultTitle"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["source.resultTitle"].label, "Turn notes into understanding")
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
