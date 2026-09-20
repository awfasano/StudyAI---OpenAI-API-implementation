import RevenueCat
import Foundation
import StoreKit
import FirebaseAuth

enum StudyPurchaseError: LocalizedError {
    case signInRequired, accountChanged, unavailable, operationInProgress, cancelled
    case verificationPending
    var errorDescription: String? {
        switch self {
        case .signInRequired: return "Sign in before buying or restoring Premium."
        case .accountChanged: return "Your account changed. Reopen Premium for your current account."
        case .unavailable: return "The App Store service is unavailable. Please try again."
        case .operationInProgress: return "Another purchase or restore is still in progress."
        case .cancelled: return "The purchase was cancelled."
        case .verificationPending: return "The App Store finished, but Premium could not be verified with the study service yet. Do not buy again. Try Restore Purchases when connected."
        }
    }
}

final class IAPManager {
    enum PremiumPackageKind { case monthly, annual }
    static let shared = IAPManager()
    private init() {}
    private var authListener: AuthStateDidChangeListenerHandle?
    private var premiumByUserID: [String: Bool] = [:]
    private var migrationMessages: [String: String] = [:]

    func migrationMessage() -> String? {
        guard let uid = Auth.auth().currentUser?.uid else { return nil }
        return migrationMessages[uid]
    }
    private var identityRequests: [(String, (Result<Void, Error>) -> Void)] = []
    private var identityInFlight = false
    private var billingReserved = false
    private var billingUserID: String?

    func start() {
        guard authListener == nil else { return }
        authListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            DispatchQueue.main.async {
                guard let self else { return }
                self.premiumByUserID = [:]
                KeychainHelper.shared.save(false, forKey: "premium")
                guard let uid = user?.uid, Auth.auth().currentUser?.uid == uid else { return }
                self.ensureIdentity(uid) { _ in }
            }
        }
    }

    func isPremium() -> Bool {
        guard let uid = Auth.auth().currentUser?.uid, Purchases.isConfigured, Purchases.shared.appUserID == uid else { return false }
        return premiumByUserID[uid] ?? false
    }

    func getSubscriptionStatus(completion: ((Bool) -> Void)?) {
        subscriptionStatus { result in completion?((try? result.get()) ?? false) }
    }

    func subscriptionStatus(completion: @escaping (Result<Bool, Error>) -> Void) {
        DispatchQueue.main.async {
            guard let uid = Auth.auth().currentUser?.uid else { completion(.failure(StudyPurchaseError.signInRequired)); return }
            self.ensureIdentity(uid) { identity in
                guard case .success = identity else { completion(identity.map { false }); return }
                StudyAccessManager.shared.accessSnapshot(for: .generator) { snapshot in
                    guard Self.identityMatches(requested: uid, authenticated: Auth.auth().currentUser?.uid, customer: Purchases.shared.appUserID) else { completion(.failure(StudyPurchaseError.accountChanged)); return }
                    guard snapshot.errorMessage == nil else {
                        self.premiumByUserID.removeValue(forKey: uid)
                        completion(.failure(StudyAccessError.unavailable)); return
                    }
                    self.premiumByUserID[uid] = snapshot.isPremium
                    completion(.success(snapshot.isPremium))
                }
            }
        }
    }

    func fetchPremiumPackages(completion: @escaping (Package?, Package?) -> Void) {
        guard Purchases.isConfigured else { DispatchQueue.main.async { completion(nil, nil) }; return }
        Purchases.shared.getOfferings { offerings, error in
            let current = error == nil ? (offerings?.current ?? offerings?.offering(identifier: "default")) : nil
            let packages = current?.availablePackages ?? []
            let monthly = packages.first { $0.identifier == "$rc_monthly" || $0.packageType == .monthly || $0.storeProduct.productIdentifier == "com.waitedco.StudyAI.premium_monthly" }
            let annual = packages.first { $0.identifier == "$rc_annual" || $0.packageType == .annual || $0.storeProduct.productIdentifier == "com.waitedco.StudyAI.premium_annual" }
            DispatchQueue.main.async { completion(monthly, annual) }
        }
    }

    func buyPremium(package: Package, completion: @escaping (Bool) -> Void) {
        purchase(package: package) { completion((try? $0.get()) ?? false) }
    }

    func purchase(package: Package, completion: @escaping (Result<Bool, Error>) -> Void) {
        beginBilling { uid, finish in
            Purchases.shared.purchase(package: package) { _, info, error, cancelled in
                DispatchQueue.main.async {
                    if cancelled { finish(nil, StudyPurchaseError.cancelled) }
                    else { finish(info, error) }
                }
            }
        } completion: { completion($0) }
    }

    func restorePurchases(completion: @escaping (Bool) -> Void) {
        restore { completion((try? $0.get()) ?? false) }
    }

    func restore(completion: @escaping (Result<Bool, Error>) -> Void) {
        beginBilling { _, finish in
            Purchases.shared.restorePurchases { info, error in DispatchQueue.main.async { finish(info, error) } }
        } completion: { completion($0) }
    }

    private func beginBilling(operation: @escaping (String, @escaping (CustomerInfo?, Error?) -> Void) -> Void,
                              completion: @escaping (Result<Bool, Error>) -> Void) {
        DispatchQueue.main.async {
            guard !self.billingReserved else { completion(.failure(StudyPurchaseError.operationInProgress)); return }
            guard let uid = Auth.auth().currentUser?.uid else { completion(.failure(StudyPurchaseError.signInRequired)); return }
            self.billingReserved = true
            self.ensureIdentity(uid) { result in
                guard case .success = result else {
                    self.billingReserved = false
                    completion(result.map { false }); return
                }
                self.billingUserID = uid
                operation(uid) { info, error in
                    self.billingUserID = nil
                    self.billingReserved = false
                    self.finishBilling(info: info, error: error, userID: uid, completion: completion)
                    self.processIdentityQueue()
                }
            }
        }
    }

    private func ensureIdentity(_ uid: String, completion: @escaping (Result<Void, Error>) -> Void) {
        guard Purchases.isConfigured else { completion(.failure(StudyPurchaseError.unavailable)); return }
        identityRequests.append((uid, completion))
        processIdentityQueue()
    }

    private func processIdentityQueue() {
        guard !identityInFlight, !identityRequests.isEmpty else { return }
        let (uid, completion) = identityRequests.removeFirst()
        guard Auth.auth().currentUser?.uid == uid else { completion(.failure(StudyPurchaseError.accountChanged)); processIdentityQueue(); return }
        // Do not switch SDK identity while an App Store flow belongs to another account.
        if let billingUserID, billingUserID != uid { completion(.failure(StudyPurchaseError.operationInProgress)); processIdentityQueue(); return }
        if Purchases.shared.appUserID == uid { completion(.success(())); processIdentityQueue(); return }
        identityInFlight = true
        let wasAnonymous = Purchases.shared.isAnonymous
        let logIn: (Bool) -> Void = { anonymousHadPremium in
            Purchases.shared.logIn(uid) { info, _, error in
                DispatchQueue.main.async {
                    self.identityInFlight = false
                    if let error { completion(.failure(error)) }
                    else if !Self.identityMatches(requested: uid, authenticated: Auth.auth().currentUser?.uid, customer: Purchases.shared.appUserID) { completion(.failure(StudyPurchaseError.accountChanged)) }
                    else {
                        if Self.needsMigrationNotice(wasAnonymous: wasAnonymous, anonymousHadPremium: anonymousHadPremium, identifiedHasPremium: Self.hasPremium(info)) {
                            self.migrationMessages[uid] = "A subscription was found on this device before sign-in. Use Restore Purchases to associate your existing subscription with this account. The App Store may ask you to confirm its account."
                        }
                        completion(.success(()))
                    }
                    self.processIdentityQueue()
                }
            }
        }
        if wasAnonymous {
            // Observe the previous anonymous receipt before identifying the user.
            // Restoring can transfer ownership, so it always remains user-initiated.
            Purchases.shared.getCustomerInfo { info, _ in
                DispatchQueue.main.async {
                    guard Auth.auth().currentUser?.uid == uid else {
                        self.identityInFlight = false
                        completion(.failure(StudyPurchaseError.accountChanged))
                        self.processIdentityQueue()
                        return
                    }
                    logIn(Self.hasPremium(info))
                }
            }
        } else { logIn(false) }
    }

    private func finishBilling(info: CustomerInfo?, error: Error?, userID: String, completion: @escaping (Result<Bool, Error>) -> Void) {
        guard Self.identityMatches(requested: userID, authenticated: Auth.auth().currentUser?.uid, customer: Purchases.shared.appUserID) else {
            completion(.failure(StudyPurchaseError.accountChanged)); return
        }
        if let error { premiumByUserID.removeValue(forKey: userID); completion(.failure(error)); return }
        guard info != nil else { completion(.failure(StudyPurchaseError.unavailable)); return }
        StudyAccessManager.shared.syncBilling { result in
            guard Self.identityMatches(requested: userID, authenticated: Auth.auth().currentUser?.uid, customer: Purchases.shared.appUserID) else { completion(.failure(StudyPurchaseError.accountChanged)); return }
            switch result {
            case .failure:
                self.premiumByUserID.removeValue(forKey: userID)
                completion(.failure(StudyPurchaseError.verificationPending))
            case .success(let access):
                self.premiumByUserID[userID] = access.isPremium
                if access.isPremium { self.migrationMessages.removeValue(forKey: userID) }
                completion(.success(access.isPremium))
            }
        }
    }

    private static func hasPremium(_ info: CustomerInfo?) -> Bool {
        ["premium", "Premium", "pro", "Pro"].contains { info?.entitlements[$0]?.isActive == true }
    }
    static func needsMigrationNotice(wasAnonymous: Bool, anonymousHadPremium: Bool, identifiedHasPremium: Bool) -> Bool {
        wasAnonymous && anonymousHadPremium && !identifiedHasPremium
    }

    static func identityMatches(requested: String, authenticated: String?, customer: String) -> Bool {
        !requested.isEmpty && requested == authenticated && requested == customer
    }
}
