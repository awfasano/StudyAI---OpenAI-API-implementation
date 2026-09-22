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
        app.launchArguments = ["--preview-progress-storage"]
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
        app.launchArguments = ["--preview-progress-storage"]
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
        app.launchArguments = ["--preview-progress-storage"]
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
        app.launchArguments = ["--preview-progress-storage"]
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
        app.launchArguments = ["--preview-progress-storage"]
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
        XCTAssertTrue(app.navigationBars["Attached material"].waitForExistence(timeout: 5))
        let source = app.staticTexts["chat.sourceBody"]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        XCTAssertTrue(source.label.contains("Card 1"))
        XCTAssertTrue(source.label.contains("Question:"))
        XCTAssertTrue(source.label.contains("A mutation replaces an amino acid"))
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

    func testAIPermissionDeclinePreservesNotesAndAcceptanceContinuesLocalPreview() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-source-study", "--preview-ai-consent"]
        app.launch()
        let notes = app.textViews["source.text"]
        XCTAssertTrue(notes.waitForExistence(timeout: 15))
        notes.tap()
        notes.typeText("Water crosses cell membranes by osmosis.")
        let keyboardDone = app.buttons["Done typing"].firstMatch
        XCTAssertTrue(keyboardDone.waitForExistence(timeout: 5))
        keyboardDone.tap()
        tap(app.buttons["source.generate"], in: app)
        XCTAssertTrue(app.buttons["aiConsent.decline"].waitForExistence(timeout: 5))
        screenshot(app, name: "OpenAI permission before any content is sent")
        tap(app.buttons["aiConsent.decline"], in: app)
        XCTAssertTrue(app.staticTexts["source.error"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["source.error"].label.contains("Nothing was sent to OpenAI"))
        XCTAssertEqual(notes.value as? String, "Water crosses cell membranes by osmosis.")
        tap(app.buttons["source.generate"], in: app)
        tap(app.buttons["aiConsent.allow"], in: app)
        XCTAssertTrue(app.buttons["source.practice"].waitForExistence(timeout: 10))
        screenshot(app, name: "Study set after consent with a local fixture client")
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


    func testQuizResumesAfterRelaunchAndFeedsWeakSpotReview() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-study-shell"]
        app.launch()
        tap(app.buttons["Library"], in: app)
        tap(app.buttons["tests.ap-biology-cells-check"], in: app)
        tap(app.buttons["test.option.0"], in: app)
        tap(app.buttons["test.next"], in: app)
        tap(app.buttons["test.option.0"], in: app)
        app.terminate()
        app.launchArguments = ["--preview-progress", "--preserve-progress-preview"]
        app.launch()
        let resume = app.buttons["progress.resume.ap-biology-cells-check"]
        tap(resume, in: app)
        XCTAssertEqual(app.staticTexts["test.progress"].label, "QUESTION 2 OF 5")
        XCTAssertTrue(app.buttons["test.option.0"].isSelected)
        screenshot(app, name: "Resumed quiz answers")
        for _ in 0..<3 { tap(app.buttons["test.next"], in: app) }
        tap(app.buttons["test.submit"], in: app)
        tapAlertButton("Submit answers", in: app)
        XCTAssertEqual(app.staticTexts["test.score"].label, "0 / 5")
        tap(app.buttons["test.close"], in: app)
        XCTAssertTrue(app.staticTexts["progress.weakCount"].label.contains("5 ideas"))
        screenshot(app, name: "Weak spot review queue")
        tap(app.buttons["progress.weakReview"], in: app)
        XCTAssertEqual(app.staticTexts["test.progress"].label, "QUESTION 1 OF 5")
        // Review order is stable by question ID when dates are equal.
        for index in 0..<5 {
            let prompt = app.staticTexts["test.question"].label
            let correct = prompt.contains("pond") ? 1 : prompt.contains("membrane bag") ? 2 : prompt.contains("electron transport") ? 0 : prompt.contains("hormone") ? 1 : 3
            tap(app.buttons["test.option.\(correct)"], in: app)
            tap(app.buttons[index == 4 ? "test.submit" : "test.next"], in: app)
        }
        tapAlertButton("Submit answers", in: app)
        XCTAssertEqual(app.staticTexts["test.score"].label, "5 / 5")
        tap(app.buttons["test.close"], in: app)
        XCTAssertEqual(app.staticTexts["progress.weakCount"].label, "Every attempt teaches us more.")
    }

    func testDailySessionAndOfflineShelfOpenWithoutSignIn() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-progress"]
        app.launch()
        XCTAssertTrue(app.buttons["progress.daily"].waitForExistence(timeout: 10))
        screenshot(app, name: "Personal daily study session")
        tap(app.buttons["progress.daily"], in: app)
        XCTAssertEqual(app.staticTexts["test.progress"].label, "QUESTION 1 OF 5")
        tap(app.buttons["test.close"], in: app)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "progress.resume.")).firstMatch.exists)
    }

    func testTestPrepShowsPlanEvidenceAndDownloadedSetAfterRelaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-test-prep"]
        app.launch()
        let notes = app.textViews["source.text"]
        tap(notes, in: app)
        notes.typeText("Active recall means retrieving an idea before checking notes. Spaced practice spreads review across several days. Mistakes show what to review next.")
        app.buttons["Done typing"].firstMatch.tap()
        tap(app.buttons["source.generate"], in: app)
        XCTAssertTrue(app.staticTexts["source.resultTitle"].waitForExistence(timeout: 10))
        tap(app.buttons["Complete Focus the material"], in: app)
        XCTAssertTrue(app.buttons["Unmark Focus the material"].exists)
        screenshot(app, name: "Test tomorrow study plan")
        tap(app.buttons["source.offline"], in: app)
        XCTAssertFalse(app.buttons["source.offline"].isEnabled)
        tap(app.buttons["Show explanation"].firstMatch, in: app)
        let evidence = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "source.evidence.")).firstMatch
        tap(evidence, in: app)
        XCTAssertTrue(app.navigationBars["Check the source"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Active recall means retrieving")).firstMatch.exists)
        screenshot(app, name: "Explanation source paragraph")
        app.terminate()
        app.launchArguments = ["--preview-progress", "--preserve-progress-preview"]
        app.launch()
        let offline = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "progress.offline.")).firstMatch
        tap(offline, in: app)
        XCTAssertTrue(app.staticTexts["source.resultTitle"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Unmark Focus the material"].exists)
        tap(app.buttons["source.quiz"], in: app)
        XCTAssertEqual(app.staticTexts["test.progress"].label, "QUESTION 1 OF 10")
    }

    func testFreeResponseCoachRetriesKeepsAnswerAndOffersRevision() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-free-response-coach"]
        app.launch()
        let answer = app.textViews["coach.answer"]
        tap(answer, in: app)
        answer.typeText("The enzyme rate increases as temperature increases because molecules collide more often. At very high temperatures the protein changes shape, which reduces active sites that can bind substrate.")
        if app.buttons["Done typing"].firstMatch.exists { app.buttons["Done typing"].firstMatch.tap() }
        tap(app.buttons["coach.submit"], in: app)
        XCTAssertTrue(app.staticTexts["coach.error"].waitForExistence(timeout: 10))
        XCTAssertTrue((answer.value as? String)?.contains("enzyme rate") == true)
        tap(app.buttons["coach.submit"], in: app)
        XCTAssertTrue(app.otherElements["coach.feedback"].waitForExistence(timeout: 10) || app.staticTexts["coach.feedback"].exists)
        screenshot(app, name: "AP free response coach feedback local preview")
        tap(app.buttons["coach.showHint"], in: app)
        XCTAssertTrue(app.staticTexts["coach.hint"].exists)
        tap(app.buttons["coach.revise"], in: app)
        XCTAssertTrue((answer.value as? String)?.contains("enzyme rate") == true)
    }

    func testPublicLibraryOpensPackAndCompletesPracticeWithoutNetwork() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-public-library", "--preview-progress-storage"]
        app.launch()
        XCTAssertTrue(app.staticTexts["publicLibrary.preview"].waitForExistence(timeout: 15))
        tap(app.buttons["publicLibrary.pack.ap-calculus-derivatives"], in: app)
        XCTAssertTrue(app.staticTexts["publicPack.offline"].waitForExistence(timeout: 10))
        screenshot(app, name: "Public AP pack local preview")
        tap(app.buttons["publicPack.quiz"], in: app)
        XCTAssertEqual(app.staticTexts["test.progress"].label, "QUESTION 1 OF 2")
        tap(app.buttons["test.option.0"], in: app)
        tap(app.buttons["test.next"], in: app)
        tap(app.buttons["test.option.0"], in: app)
        tap(app.buttons["test.submit"], in: app)
        tapAlertButton("Submit answers", in: app)
        XCTAssertTrue(app.staticTexts["test.score"].waitForExistence(timeout: 10))
        screenshot(app, name: "Public AP pack quiz results local preview")
        tap(app.buttons["test.close"], in: app)
        XCTAssertTrue(app.buttons["publicPack.cards"].waitForExistence(timeout: 10))
    }

    func testClassStudyPackCanContributePracticeAndFlagContentLocally() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-shared-packs"]
        app.launch()
        tap(app.buttons["packs.create"], in: app)
        tap(app.textFields["packs.title"], in: app)
        app.textFields["packs.title"].typeText("Our transport notes")
        tap(app.textViews["packs.notes"], in: app)
        app.textViews["packs.notes"].typeText("Water moves across a selectively permeable membrane. Check the concentration difference and pressure.")
        tap(app.buttons["Done typing"].firstMatch, in: app)
        tap(app.buttons["packs.publish"], in: app)
        XCTAssertTrue(app.navigationBars["Pack shared"].waitForExistence(timeout: 10))
        tap(app.navigationBars["Pack shared"].buttons["Done"], in: app)
        tap(app.buttons["packs.open.11111111-1111-4111-8111-111111111111"], in: app)
        tap(app.buttons["Take 1-question quiz"], in: app)
        XCTAssertEqual(app.staticTexts["test.progress"].label, "QUESTION 1 OF 1")
        tap(app.buttons["test.close"], in: app)
        tap(app.buttons["packs.report"], in: app)
        tap(app.textViews["packs.feedbackText"], in: app)
        app.textViews["packs.feedbackText"].typeText("Could we add an example of water moving through the membrane?")
        tap(app.buttons["Done typing"].firstMatch, in: app)
        tap(app.buttons["packs.sendFeedback"], in: app)
        XCTAssertTrue(app.staticTexts["Could we add an example of water moving through the membrane?"].waitForExistence(timeout: 10))
        screenshot(app, name: "Shared class pack feedback local preview")
        tap(app.buttons["Record a resolution"], in: app)
        tap(app.textViews["packs.feedbackText"], in: app)
        app.textViews["packs.feedbackText"].typeText("We reviewed this with the class and will add an osmosis example.")
        tap(app.buttons["Done typing"].firstMatch, in: app)
        tap(app.buttons["packs.sendFeedback"], in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Resolution: We reviewed")).firstMatch.waitForExistence(timeout: 10))
    }

    func testAPHomeOpensProgressCoachAndTestTomorrow() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-study-shell"]
        app.launch()
        tap(app.buttons["ap.progress"], in: app)
        XCTAssertTrue(app.navigationBars["My progress"].waitForExistence(timeout: 10))
        tap(app.navigationBars["My progress"].buttons["Done"], in: app)
        screenshot(app, name: "AP study tools")
        tap(app.buttons["ap.coach"], in: app)
        XCTAssertTrue(app.navigationBars["Free-response coach"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["coach.signIn"].exists)
        tap(app.buttons["coach.close"], in: app)
        tap(app.buttons["ap.testTomorrow"], in: app)
        XCTAssertTrue(app.switches["prep.mode"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.switches["prep.mode"].value as? String, "1")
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

    func testPremiumDisclosuresAndLegalLinksRemainReachable() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-study-shell"]
        app.launch()
        tap(app.buttons["Explore Premium"], in: app)
        let monthly = app.buttons["paywall.monthly"]
        tap(monthly, in: app)
        XCTAssertGreaterThanOrEqual(monthly.frame.height, 44)
        XCTAssertLessThanOrEqual(monthly.frame.maxX, app.frame.maxX)
        screenshot(app, name: "Premium plans at the system text size")
        let renewal = app.staticTexts["paywall.renewal"]
        XCTAssertTrue(renewal.waitForExistence(timeout: 5))
        XCTAssertTrue(renewal.label.contains("automatically renews"))
        XCTAssertTrue(renewal.label.contains("does not cancel"))
        tap(app.buttons["paywall.privacy"], in: app)
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 20))
        screenshot(app, name: "Privacy policy from Premium")
        tap(app.buttons["Close"].firstMatch, in: app)
        tap(app.buttons["paywall.terms"], in: app)
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 20))
        screenshot(app, name: "Terms of Use from Premium")
        tap(app.buttons["Close"].firstMatch, in: app)
        XCTAssertTrue(app.buttons["paywall.restore"].exists)
    }

    func testLibraryAndPracticeRemainUsableInLandscape() {
        let app = XCUIApplication()
        app.launchArguments = ["--preview-progress-storage"]
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launch()
        tap(app.buttons["exploreAPLibrary"], in: app)
        tap(app.buttons["library.ap-biology"], in: app)
        screenshot(app, name: "AP Biology in landscape")
        tap(app.buttons["library.practice"], in: app)
        XCTAssertTrue(app.buttons["practice.card"].waitForExistence(timeout: 10))
        tap(app.buttons["practice.card"], in: app)
        tap(app.buttons["practice.gotIt"], in: app)
        screenshot(app, name: "Flashcards in landscape")
    }
}
