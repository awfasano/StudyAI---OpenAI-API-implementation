import StoreKit
import UIKit

/// Asks for an App Store rating after a genuinely good study moment.
///
/// Offered only after the learner submits a practice round with a solid score, from the
/// 2nd such round onward, at most once per app version and no more than every 120 days.
/// It is never triggered by errors, sign-in, or purchase flows.
struct ReviewPrompter {
    static let requiredGoodRounds = 2
    static let minimumScoreRatio = 0.6
    static let minimumSpacing: TimeInterval = 120 * 24 * 60 * 60

    private let defaults: UserDefaults
    private let appVersion: String
    private let now: () -> Date

    private enum Keys {
        static let goodRounds = "studyai.review.goodRounds"
        static let lastVersion = "studyai.review.lastVersion"
        static let lastDate = "studyai.review.lastDate"
    }

    init(defaults: UserDefaults = .standard,
         appVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0",
         now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.appVersion = appVersion
        self.now = now
    }

    /// Records a submitted round and returns true if a prompt should be shown now.
    /// Marks the prompt as attempted when it returns true.
    func recordRoundAndShouldPrompt(score: Int?, total: Int) -> Bool {
        guard let score, total > 0, Double(score) / Double(total) >= Self.minimumScoreRatio else { return false }
        let rounds = defaults.integer(forKey: Keys.goodRounds) + 1
        defaults.set(rounds, forKey: Keys.goodRounds)
        guard rounds >= Self.requiredGoodRounds, defaults.string(forKey: Keys.lastVersion) != appVersion else { return false }
        if let last = defaults.object(forKey: Keys.lastDate) as? Date, now().timeIntervalSince(last) < Self.minimumSpacing { return false }
        defaults.set(appVersion, forKey: Keys.lastVersion)
        defaults.set(now(), forKey: Keys.lastDate)
        return true
    }

    @MainActor
    static func requestInActiveScene() {
        guard #available(iOS 16.0, *),
              let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }) else { return }
        AppStore.requestReview(in: scene)
    }
}
