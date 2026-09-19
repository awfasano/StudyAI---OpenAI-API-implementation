import Foundation

struct TestPrepPreferences: Codable, Equatable {
    var testDate: Date = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    var availableMinutes = 45
}

struct TestPrepBlock: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let minutes: Int
    let instructions: String
}

struct TestPrepPlan: Codable, Equatable {
    let testDate: Date
    let availableMinutes: Int
    let questionCount: Int
    let blocks: [TestPrepBlock]
    let timeWasReduced: Bool

    static func build(_ preferences: TestPrepPreferences, questionCount: Int, now: Date = Date()) throws -> TestPrepPlan {
        guard preferences.testDate.timeIntervalSince1970.isFinite,
              preferences.testDate > now, (15...180).contains(preferences.availableMinutes),
              SourceStudyLimits.questionCountOptions.contains(questionCount) else { throw TestPrepError.invalidTime }
        let untilTest = Int(min(10_000, preferences.testDate.timeIntervalSince(now) / 60))
        let total = min(preferences.availableMinutes, untilTest)
        guard total >= max(15, questionCount + 8) else { throw TestPrepError.insufficientTime }
        let breakMinutes = total >= 45 ? 5 : 0
        let quiz = max(questionCount, (total - breakMinutes) * 2 / 5)
        let recall = max(2, (total - breakMinutes - quiz) / 5)
        let review = max(3, (total - breakMinutes - quiz) / 3)
        let guide = total - breakMinutes - quiz - recall - review
        var blocks = [
            TestPrepBlock(id: "guide", title: "Focus the material", minutes: guide, instructions: "Read the guide and key points. Mark unfamiliar ideas; spend less time on what you already understand."),
            TestPrepBlock(id: "recall", title: "Recall before you look", minutes: recall, instructions: "Close the guide. Explain the main ideas aloud, then check the five flashcards.")
        ]
        if breakMinutes > 0 { blocks.append(TestPrepBlock(id: "break", title: "Take a short break", minutes: breakMinutes, instructions: "Step away from the screen, stretch, and come back to practice.")) }
        blocks += [
            TestPrepBlock(id: "quiz", title: "Try your \(questionCount)-question quiz", minutes: quiz, instructions: "Answer without looking at the notes. This is a practice estimate; difficult questions may take longer."),
            TestPrepBlock(id: "review", title: "Repair the gaps", minutes: review, instructions: "Review missed answers and their linked source material. Write a short reminder for the ideas you want to revisit before the test.")
        ]
        return TestPrepPlan(testDate: preferences.testDate, availableMinutes: total, questionCount: questionCount, blocks: blocks, timeWasReduced: total < preferences.availableMinutes)
    }

    func validate() throws {
        guard testDate.timeIntervalSince1970.isFinite, (15...180).contains(availableMinutes),
              SourceStudyLimits.questionCountOptions.contains(questionCount), (4...5).contains(blocks.count),
              blocks.map(\.id) == (blocks.count == 5 ? ["guide", "recall", "break", "quiz", "review"] : ["guide", "recall", "quiz", "review"]),
              blocks.allSatisfy({ (1...180).contains($0.minutes) && !$0.title.isEmpty && $0.title.count <= 120 && !$0.instructions.isEmpty && $0.instructions.count <= 500 }),
              blocks.reduce(0, { $0 + $1.minutes }) == availableMinutes else { throw SourceStudyError.invalidResponse }
    }
}

enum TestPrepError: LocalizedError {
    case invalidTime, insufficientTime
    var errorDescription: String? {
        switch self {
        case .invalidTime: return "Choose a future test date and 15–180 minutes of study time."
        case .insufficientTime: return "There isn't enough time for this quiz plus review. Choose fewer questions, allow more study time, or check the test date."
        }
    }
}
