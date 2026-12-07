import Foundation

/// Device-side signals for public study packs: which packs are new to this
/// learner, and the best quiz score they have reached. Scores come from the
/// existing per-account practice history, so they follow the signed-in account
/// (or the guest profile) and never leave the device on their own.
enum PublicPackProgress {
    /// A pack counts as new for three weeks after it is published or updated,
    /// until the learner opens it.
    static let newWindow: TimeInterval = 21 * 24 * 60 * 60

    struct Score: Equatable {
        let correct: Int
        let total: Int
        var label: String { "Best \(correct)/\(total)" }
        var isMastered: Bool { total > 0 && correct == total }
    }

    /// Best result across every saved attempt at any edition of this pack.
    static func bestScore(packID: String, attempts: [StudyAttempt]) -> Score? {
        let prefix = "public-pack:\(packID):v"
        let scores = attempts.filter { $0.test.id.hasPrefix(prefix) && !$0.questions.isEmpty }
            .map { Score(correct: $0.score, total: $0.questions.count) }
        return scores.max { lhs, rhs in
            let left = Double(lhs.correct) / Double(lhs.total), right = Double(rhs.correct) / Double(rhs.total)
            return left == right ? lhs.total < rhs.total : left < right
        }
    }

    /// Catalog timestamps are Unix milliseconds; accept seconds defensively.
    static func publishedDate(_ updatedAt: Double) -> Date {
        Date(timeIntervalSince1970: updatedAt > 100_000_000_000 ? updatedAt / 1000 : updatedAt)
    }

    static func isNew(_ summary: PublicStudyPackSummary, opened: Set<String>, now: Date = Date()) -> Bool {
        guard !opened.contains(summary.id) else { return false }
        let age = now.timeIntervalSince(publishedDate(summary.updatedAt))
        return age >= -86_400 && age < newWindow
    }

    /// Home ordering: new packs first, then ones not yet quizzed, then the rest
    /// by lowest best score so weaker topics resurface. Newest breaks ties.
    static func recommended(_ packs: [PublicStudyPackSummary], courseID: String, opened: Set<String>,
                            attempts: [StudyAttempt], now: Date = Date(), limit: Int = 3) -> [PublicStudyPackSummary] {
        func rank(_ pack: PublicStudyPackSummary) -> (Int, Double) {
            if isNew(pack, opened: opened, now: now) { return (0, 0) }
            guard let score = bestScore(packID: pack.id, attempts: attempts) else { return (1, 0) }
            return (score.isMastered ? 3 : 2, Double(score.correct) / Double(score.total))
        }
        return packs.filter { $0.courseID == courseID }
            .sorted { lhs, rhs in
                let left = rank(lhs), right = rank(rhs)
                if left.0 != right.0 { return left.0 < right.0 }
                if left.1 != right.1 { return left.1 < right.1 }
                return lhs.updatedAt > rhs.updatedAt
            }
            .prefix(limit).map { $0 }
    }
}

extension PublicStudyPackSummary {
    /// "8 cards · 12 questions", leaving out an empty part ("12 questions").
    var contentsLabel: String {
        let parts = [(cardCount, "card", "cards"), (questionCount, "question", "questions")]
            .filter { $0.0 > 0 }.map { "\($0.0) \($0.0 == 1 ? $0.1 : $0.2)" }
        return parts.isEmpty ? "Notes" : parts.joined(separator: " · ")
    }
}

/// Remembers which public packs were opened on this device, for "New" badges.
/// Pack IDs are public catalog identifiers, not personal data.
final class PublicPackOpenedStore {
    static let shared = PublicPackOpenedStore()
    private let defaults: UserDefaults
    private let key = "publicPacks.openedIDs"

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var openedIDs: Set<String> { Set(defaults.stringArray(forKey: key) ?? []) }

    func markOpened(_ id: String) {
        var ids = defaults.stringArray(forKey: key) ?? []
        guard !ids.contains(id) else { return }
        ids.append(id)
        defaults.set(Array(ids.suffix(500)), forKey: key)
    }
}
