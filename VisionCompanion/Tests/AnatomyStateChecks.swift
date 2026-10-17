import Foundation
import StudySpatialCore

/// Exercises real app state in isolated defaults suites; no UI, live service, or user progress.
@main @MainActor
struct AnatomyStateChecks {
    static func main() throws {
        let checks: [(String, () throws -> Void)] = [
            ("system filters retain a visible selection", systemFilterInvariant),
            ("cross-system selection and isolation agree", selectionAndIsolation),
            ("view reset and rotation remain usable", resetAndRotation),
            ("invalid and repeated answers cannot change a round", answerValidation),
            ("navigation and unanswered lookup stay in bounds", boundedNavigation),
            ("answers and navigation survive reconstruction", persistenceRoundTrip),
            ("corrupt and unsupported saved data starts fresh", corruptSnapshotRecovery),
            ("removed IDs and invalid option indices are discarded", invalidSavedEntries),
            ("saved positions clamp and invalid rounds recover", restoredRoundBounds),
            ("changed question signatures invalidate old answers", changedQuestionSignatures),
            ("review list stays fixed while corrected misses clear", frozenReviewAndCorrections),
            ("completion and new rounds preserve learning history", completionAndNewRound)
        ]
        var failures: [String] = []
        for (name, run) in checks {
            do { try run(); print("PASS: \(name)") }
            catch { failures.append("\(name): \(error)"); print("FAIL: \(name): \(error)") }
        }
        guard failures.isEmpty else { throw Failure(failures.joined(separator: "\n")) }
        print("AnatomyState: \(checks.count) reliability checks passed; isolated local defaults, no network requests.")
    }

    private static func systemFilterInvariant() throws {
        let state = AnatomyState()
        for part in AnatomyPart.allCases {
            state.select(part)
            for system in AnatomySystem.allCases {
                state.system = system
                try check(!state.visibleParts.isEmpty, "Every declared system must have visible anatomy")
                try check(state.visibleParts.contains(state.selectedPart), "Selection must remain in the filtered model")
                try check(system == .all || state.selectedPart.system == system, "Detail selection must match system")
                try check(state.visibleParts.allSatisfy { system == .all || $0.system == system }, "Filter must not leak unrelated parts")
            }
        }
    }

    private static func selectionAndIsolation() throws {
        let state = AnatomyState()
        let first = AnatomyPart.allCases[0]
        guard let other = AnatomyPart.allCases.first(where: { $0.system != first.system }) else {
            throw Failure("Catalog needs more than one system")
        }
        state.system = first.system
        state.select(other)
        try check(state.system == .all && state.selectedPart == other, "Selecting outside the filter must reveal the selected part")
        state.isolateSelection = true
        try check(state.visibleParts == [other], "Isolation must show exactly the selected part")
        state.system = first.system
        try check(state.visibleParts == [state.selectedPart] && state.selectedPart.system == first.system, "Changing system while isolated must update model and details together")
        state.isolateSelection = false
        try check(state.visibleParts.allSatisfy { $0.system == first.system }, "Leaving isolation must restore the system filter")
    }

    private static func resetAndRotation() throws {
        let state = AnatomyState()
        state.system = AnatomyPart.allCases[0].system
        let chosen = state.selectedPart
        state.rotate(by: 390)
        try check(abs(state.rotation - 30) < 0.0001, "Large rotations must wrap")
        state.rotate(by: -750)
        try check(state.rotation.isFinite && abs(state.rotation) < 360, "Negative rotations must stay bounded")
        let before = state.rotation
        for invalid in [Double.nan, .infinity, -.infinity] { state.rotate(by: invalid) }
        try check(state.rotation == before, "Nonfinite input must not poison geometry")
        state.rotate(by: .greatestFiniteMagnitude)
        try check(state.rotation.isFinite && abs(state.rotation) < 360, "Very large finite input must stay usable")
        state.isolateSelection = true
        state.showLabels = false
        state.resetView()
        try check(state.rotation == 0 && !state.isolateSelection && state.showLabels, "Reset must restore view controls")
        try check(state.selectedPart == chosen && state.system == chosen.system, "Reset view must not unexpectedly navigate away")
    }

    private static func answerValidation() throws {
        let environment = Environment(); defer { environment.cleanup() }
        let practice = AnatomyPractice(defaults: environment.defaults)
        let question = practice.current
        practice.answer(-1)
        practice.answer(question.options.count)
        practice.answer(Int.max)
        try check(practice.answers.isEmpty && practice.history.isEmpty, "Invalid choices cannot affect history or score")
        let wrong = wrongChoice(question)
        practice.answer(wrong)
        practice.answer(question.correctIndex)
        try check(practice.answers[question.id] == wrong && practice.history[question.id] == wrong, "A second tap cannot rewrite the recorded answer")
        try check(practice.completedCount == 1 && practice.correctCount == 0 && practice.missedIDs == [question.id], "Wrong answer must count exactly once and become reviewable")
    }

    private static func boundedNavigation() throws {
        let environment = Environment(); defer { environment.cleanup() }
        let practice = AnatomyPractice(defaults: environment.defaults)
        practice.move(-1)
        try check(practice.index == 0, "Previous at start must remain at start")
        practice.move(1)
        practice.move(Int.max)
        try check(practice.index == practice.questions.count - 1, "Huge positive offsets must saturate without overflow")
        practice.move(Int.min)
        try check(practice.index == 0, "Huge negative offsets must saturate without overflow")
        practice.answer(practice.current.correctIndex)
        practice.move(2)
        practice.findUnanswered()
        try check(practice.index == 1, "Find unanswered must choose the first remaining question")
        try check(practice.current.id == practice.questionIDs[practice.index], "Index and displayed question must agree")
    }

    private static func persistenceRoundTrip() throws {
        let environment = Environment(); defer { environment.cleanup() }
        let practice = AnatomyPractice(defaults: environment.defaults)
        practice.answer(practice.current.correctIndex)
        practice.move(1)
        practice.answer(wrongChoice(practice.current))
        practice.move(1)
        let restored = AnatomyPractice(defaults: environment.defaults)
        try check(restored.answers == practice.answers && restored.history == practice.history, "Every answer must survive reconstruction")
        try check(restored.index == practice.index && restored.current.id == practice.current.id, "Current position must be saved after navigation")
        try check(restored.correctCount == 1 && restored.completedCount == 2 && restored.missedIDs.count == 1, "Restored learning totals must match recorded answers")
        try check(restored.restorationNotice == nil, "Valid saved progress must not display an error")
    }

    private static func corruptSnapshotRecovery() throws {
        let environment = Environment(); defer { environment.cleanup() }
        environment.defaults.set(Data("not json".utf8), forKey: snapshotKey)
        var restored = AnatomyPractice(defaults: environment.defaults)
        try check(restored.restorationNotice != nil && restored.answers.isEmpty, "Malformed save must recover and explain the reset")
        restored.answer(restored.current.correctIndex)
        try check(restored.restorationNotice == nil, "A newly saved answer clears the obsolete recovery message")
        try mutateSnapshot(environment.defaults) { $0["version"] = 999 }
        restored = AnatomyPractice(defaults: environment.defaults)
        try check(restored.restorationNotice != nil && restored.answers.isEmpty && restored.history.isEmpty, "Unsupported versions must not be interpreted as current answers")
        try check(restored.questionIDs == AnatomyCatalog.questions.map(\.id), "Recovery must provide a usable full round")
    }

    private static func invalidSavedEntries() throws {
        let environment = Environment(); defer { environment.cleanup() }
        let practice = AnatomyPractice(defaults: environment.defaults)
        practice.answer(practice.current.correctIndex)
        let validID = practice.current.id
        let invalidID = AnatomyCatalog.questions[1].id
        try mutateSnapshot(environment.defaults) { snapshot in
            var history = snapshot["history"] as! [String: Any]
            var answers = snapshot["answers"] as! [String: Any]
            history[invalidID] = Int.max; answers[invalidID] = -1
            history["removed-question"] = 0; answers["removed-question"] = 0
            snapshot["history"] = history; snapshot["answers"] = answers
            snapshot["questionIDs"] = ["removed-question", validID, invalidID]
        }
        let restored = AnatomyPractice(defaults: environment.defaults)
        try check(restored.history.keys.sorted() == [validID] && restored.answers.keys.sorted() == [validID], "Unknown IDs and out-of-bounds choices must be discarded")
        try check(restored.questionIDs == [validID, invalidID], "Removed questions cannot remain in the round")
        try check(restored.current.id == validID, "Removing saved IDs must leave a valid current question")
    }

    private static func restoredRoundBounds() throws {
        let environment = Environment(); defer { environment.cleanup() }
        let practice = AnatomyPractice(defaults: environment.defaults)
        practice.answer(practice.current.correctIndex)
        let validID = practice.current.id
        let original = environment.defaults.data(forKey: snapshotKey)!
        for position in [Int.min, Int.max] {
            environment.defaults.set(original, forKey: snapshotKey)
            try mutateSnapshot(environment.defaults) { $0["index"] = position }
            let restored = AnatomyPractice(defaults: environment.defaults)
            try check(restored.index == (position < 0 ? 0 : restored.questions.count - 1), "Saved out-of-range positions must clamp")
            try check(restored.questionIDs.contains(restored.current.id), "Clamped position must remain usable")
        }
        for ids in [[validID, validID], ["removed-question"], []] {
            environment.defaults.set(original, forKey: snapshotKey)
            try mutateSnapshot(environment.defaults) { $0["questionIDs"] = ids; $0["index"] = Int.max; $0["isReview"] = true }
            let restored = AnatomyPractice(defaults: environment.defaults)
            try check(restored.questionIDs == AnatomyCatalog.questions.map(\.id) && restored.index == 0 && !restored.isReview, "Invalid or empty saved rounds must reset safely")
            try check(restored.answers.isEmpty && restored.history[validID] != nil, "Resetting an invalid round should preserve independently valid history")
        }
    }

    private static func changedQuestionSignatures() throws {
        let environment = Environment(); defer { environment.cleanup() }
        let practice = AnatomyPractice(defaults: environment.defaults)
        practice.answer(practice.current.correctIndex)
        let changedID = practice.current.id
        practice.move(1)
        practice.answer(practice.current.correctIndex)
        let unchangedID = practice.current.id
        try mutateSnapshot(environment.defaults) { snapshot in
            var signatures = snapshot["signatures"] as! [String: Any]
            signatures[changedID] = "a previous prompt, answer order, or correct key"
            snapshot["signatures"] = signatures
        }
        let restored = AnatomyPractice(defaults: environment.defaults)
        try check(restored.answers[changedID] == nil && restored.history[changedID] == nil, "Edited question content must invalidate previous credit")
        try check(restored.answers[unchangedID] != nil && restored.history[unchangedID] != nil, "Unchanged question credit must survive a neighboring content edit")
        try check(restored.learnedCount == 1 && restored.completedCount == 1, "Restored totals must exclude stale answers")
    }

    private static func frozenReviewAndCorrections() throws {
        let environment = Environment(); defer { environment.cleanup() }
        let practice = AnatomyPractice(defaults: environment.defaults)
        practice.answer(wrongChoice(practice.current))
        practice.move(1)
        practice.answer(wrongChoice(practice.current))
        let misses = practice.missedIDs
        practice.startReview()
        try check(practice.isReview && practice.questionIDs == misses && practice.answers.isEmpty, "Review must start a fresh round of recorded misses")
        let firstID = practice.current.id
        practice.answer(practice.current.correctIndex)
        try check(!practice.missedIDs.contains(firstID) && practice.questionIDs == misses, "Correcting an answer must clear its miss without shrinking the active review")
        let restored = AnatomyPractice(defaults: environment.defaults)
        try check(restored.isReview && restored.questionIDs == misses && restored.completedCount == 1, "Frozen review and its answers must survive relaunch")
        restored.move(1)
        restored.answer(restored.current.correctIndex)
        try check(restored.isComplete && restored.correctCount == 2 && restored.missedIDs.isEmpty, "Correcting every review item must complete the round and clear weak spots")
        let finishedIDs = restored.questionIDs
        restored.startReview()
        try check(restored.questionIDs == finishedIDs && restored.isComplete, "An empty weak-spot request must not create an invalid zero-question round")
    }

    private static func completionAndNewRound() throws {
        let environment = Environment(); defer { environment.cleanup() }
        let practice = AnatomyPractice(defaults: environment.defaults)
        let count = practice.questions.count
        for _ in 0..<count {
            practice.answer(practice.current.correctIndex)
            practice.move(1)
        }
        try check(practice.isComplete && practice.correctCount == count && practice.learnedCount == count, "Finishing all questions must yield the exact score")
        practice.findUnanswered()
        try check(practice.index == count - 1, "Find unanswered on a finished round must remain in bounds")
        practice.startAll()
        try check(!practice.isReview && practice.index == 0 && practice.answers.isEmpty && !practice.isComplete, "A new full round resets attempt state")
        try check(practice.learnedCount == count && practice.history.count == count, "Starting a new round must retain learning history")
        let restored = AnatomyPractice(defaults: environment.defaults)
        try check(restored.answers.isEmpty && restored.learnedCount == count, "New-round reset and retained history must both persist")
    }

    private static let snapshotKey = "anatomy.practice.v1"
    private static func wrongChoice(_ question: AnatomyQuestion) -> Int { (question.correctIndex + 1) % question.options.count }
    private static func mutateSnapshot(_ defaults: UserDefaults, _ mutate: (inout [String: Any]) -> Void) throws {
        guard let data = defaults.data(forKey: snapshotKey),
              var snapshot = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure("Test requires a saved snapshot from the real practice implementation")
        }
        mutate(&snapshot)
        defaults.set(try JSONSerialization.data(withJSONObject: snapshot, options: [.sortedKeys]), forKey: snapshotKey)
    }
    private static func check(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
        guard try condition() else { throw Failure(message) }
    }
    private struct Environment {
        let suiteName = "com.waitedco.AnatomyStateChecks." + UUID().uuidString
        let defaults: UserDefaults
        init() { defaults = UserDefaults(suiteName: suiteName)!; defaults.removePersistentDomain(forName: suiteName) }
        func cleanup() { defaults.removePersistentDomain(forName: suiteName) }
    }
    private struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }
}
