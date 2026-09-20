//
//  AppDelegate.swift
//  StudyAI
//
//  Created by Anthony Fasano on 3/14/23.
//

import UIKit
import FirebaseCore
import FirebaseAuth
import FirebaseAppCheck
@preconcurrency import FirebaseFirestore
import DeviceCheck
import Combine
import RevenueCat

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        
        AppCheck.setAppCheckProviderFactory(StudyAppCheckProviderFactory())
        FirebaseApp.configure()
        StudyFirestorePrivacy.shared.prepareForLaunch()
        Purchases.configure(withAPIKey: AppConfig.revenueCatAPIKey)
        #if DEBUG
        if !ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--preview-") }) { IAPManager.shared.start() }
        #else
        IAPManager.shared.start()
        #endif
        #if DEBUG && targetEnvironment(simulator)
        StudyReleaseQALogin.startIfRequested()
        #endif
        
        //IAPManager.shared.getSubscriptionStatus(completion: nil)
        // Override point for customization after application launch.
        return true
    }

    // MARK: UISceneSession Lifecycle

    
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // Called when a new scene session is being created.
        // Use this method to select a configuration to create the new scene with.
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
        // Called when the user discards a scene session.
        // If any sessions were discarded while the application was not running, this will be called shortly after application:didFinishLaunchingWithOptions.
        // Use this method to release any resources that were specific to the discarded scenes, as they will not return.
    }


}


#if DEBUG && targetEnvironment(simulator)
/// An opt-in harness for live QA on a dedicated simulator. This uses real
/// Firebase authentication and is absent from every Release/device binary.
/// Credentials never enter XCTest typing activities, arguments, or log output.
@MainActor private enum StudyReleaseQALogin {
    private struct Credentials: Decodable {
        let email: String
        let password: String
        let expectedUID: String
    }

    static func startIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("--release-qa-login"),
              let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let input = documents.appendingPathComponent("studyai-release-qa-login.json")
        let status = documents.appendingPathComponent("studyai-release-qa-login-status.txt")
        try? FileManager.default.removeItem(at: status)
        let credentials: Credentials
        do {
            credentials = try readAndRemove(input)
        } catch {
            writeStatus("file-error-\((error as NSError).code)", to: status)
            return
        }
        Task { @MainActor in
            do {
                try await StudyFirestorePrivacy.shared.waitUntilReady()
                guard Auth.auth().currentUser == nil || Auth.auth().currentUser?.uid == credentials.expectedUID else {
                    writeStatus("current-account-mismatch", to: status)
                    return
                }
                let result = try await Auth.auth().signIn(withEmail: credentials.email, password: credentials.password)
                guard result.user.uid == credentials.expectedUID else {
                    try? Auth.auth().signOut()
                    writeStatus("result-account-mismatch", to: status)
                    return
                }
                writeStatus("signed-in", to: status)
            } catch {
                // SDK errors may contain account information. Only a fixed,
                // non-sensitive outcome is exposed to the host QA harness.
                writeStatus("sdk-error-\((error as NSError).code)", to: status)
            }
        }
    }

    private static func readAndRemove(_ url: URL) throws -> Credentials {
        defer { try? FileManager.default.removeItem(at: url) }
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              (attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600,
              let size = attributes[.size] as? NSNumber, (1...4096).contains(size.intValue) else {
            throw CocoaError(.fileReadNoPermission)
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let data = try handle.read(upToCount: 4097), data.count <= 4096 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // Remove before decoding or starting any network operation, including
        // malformed input and authentication failures.
        try FileManager.default.removeItem(at: url)
        let value = try JSONDecoder().decode(Credentials.self, from: data)
        guard !value.email.isEmpty, value.email.utf8.count <= 320,
              !value.password.isEmpty, value.password.utf8.count <= 1024,
              !value.expectedUID.isEmpty, value.expectedUID.utf8.count <= 128 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return value
    }

    private static func writeStatus(_ value: String, to url: URL) {
        try? Data(value.utf8).write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
#endif


/// Debug credentials are opt-in, never selected merely because this is a debug
/// build or a simulator. Production binaries cannot instantiate this provider.
final class StudyAppCheckProviderFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if environment["STUDYAI_APP_CHECK_DEBUG"] == "1",
           let token = environment["FIRAAppCheckDebugToken"], !token.isEmpty {
            return AppCheckDebugProvider(app: app)
        }
        #endif
        #if targetEnvironment(simulator)
        return nil
        #else
        if #available(iOS 14.0, *), DCAppAttestService.shared.isSupported { return AppAttestProvider(app: app) }
        return DeviceCheckProvider(app: app)
        #endif
    }
}

extension Notification.Name {
    static let studyFirestorePrivacyReady = Notification.Name("StudyFirestorePrivacyReady")
}

/// Firestore's implicit disk cache is not an offline-download feature. Explicit
/// account-scoped downloads remain in StudyProgress; SDK cache stays in memory.
/// The app cannot enter a signed-in workspace while cache removal is running.
@MainActor final class StudyFirestorePrivacy: ObservableObject {
    private final class Readiness: @unchecked Sendable {
        private let lock = NSLock()
        private var ready = false
        func read() -> Bool { lock.lock(); defer { lock.unlock() }; return ready }
        func set(_ value: Bool) { lock.lock(); defer { lock.unlock() }; ready = value }
        func withDatabase<T>(_ operation: (Firestore) throws -> T) throws -> T {
            lock.lock(); defer { lock.unlock() }
            guard ready else { throw StudyAccessError.unavailable }
            return try operation(Firestore.firestore())
        }
    }
    private nonisolated static let readiness = Readiness()
    nonisolated static var mayAccessFirestore: Bool { readiness.read() }
    /// Enqueue the SDK operation inside this closure; do not return a reference
    /// for later use. Closing the readiness gate waits for this dispatch to finish.
    nonisolated static func withDatabase<T>(_ operation: (Firestore) throws -> T) throws -> T {
        try readiness.withDatabase(operation)
    }
    static let shared = StudyFirestorePrivacy()
    @Published private(set) var isReady = false
    @Published private(set) var errorMessage: String?
    private var operationID: UUID?

    private var failedDeletionUserID: String?
    var canRetryCleanup: Bool { operationID == nil }

    func prepareForLaunch() {
        guard operationID == nil else { return }
        if let pending = UserDefaults.standard.string(forKey: "studyai.firestore.pendingDeletionUID") {
            failedDeletionUserID = pending
            isReady = false
            Self.readiness.set(false)
            guard Auth.auth().currentUser == nil || Auth.auth().currentUser?.uid == pending else {
                errorMessage = "An earlier account deletion still needs to clear cached cloud data. Sign out of the current account before retrying cleanup. Its explicit offline downloads will remain."
                return
            }
            Task { do { try await purgeForDeletion(userID: pending) } catch { /* Keep the recovery screen visible. */ } }
            return
        }
        // Preserve legacy disk cache and queued writes until the user explicitly
        // requests deletion and sees the shared-cache warning.
        let database = Firestore.firestore()
        if UserDefaults.standard.bool(forKey: "studyai.firestore.memoryCacheAfterDeletion") {
            let settings = database.settings
            settings.cacheSettings = MemoryCacheSettings()
            database.settings = settings
        }
        finish()
    }

    func retryCleanup() {
        guard canRetryCleanup else { return }
        guard let uid = failedDeletionUserID else { prepareForLaunch(); return }
        Task { do { try await purgeForDeletion(userID: uid) } catch { /* Published recovery state remains visible. */ } }
    }

    func purgeForDeletion(userID: String) async throws {
        guard Auth.auth().currentUser?.uid == userID || Auth.auth().currentUser == nil else { throw StudyAIRequestError.accountChanged }
        guard operationID == nil else { throw StudyAccessError.unavailable }
        isReady = false
        Self.readiness.set(false)
        errorMessage = nil
        failedDeletionUserID = userID
        UserDefaults.standard.set(userID, forKey: "studyai.firestore.pendingDeletionUID")
        let id = UUID(); operationID = id
        UserService.reset()
        let database = Firestore.firestore()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let callback = StudyCallback<Result<Void, Error>> { continuation.resume(with: $0) }
            let fail: (Error) -> Void = { error in
                guard self.operationID == id else { return }
                // This path runs only after the SDK acknowledged a terminal
                // callback. A UI timeout alone never releases the instance lock.
                self.operationID = nil
                self.errorMessage = "Your deletion request is saved, but this device's cache cleanup needs another try. Sync any other accounts before clearing their cached cloud data."
                callback.finish(.failure(error))
            }
            database.terminate { error in
                Task { @MainActor in
                    guard self.operationID == id else { return }
                    if let error { fail(error); return }
                    guard Auth.auth().currentUser?.uid == userID || Auth.auth().currentUser == nil else {
                        fail(StudyAIRequestError.accountChanged); return
                    }
                    database.clearPersistence { error in
                        Task { @MainActor in
                            guard self.operationID == id else { return }
                            if let error { fail(error); return }
                            UserDefaults.standard.set(true, forKey: "studyai.firestore.memoryCacheAfterDeletion")
                            UserDefaults.standard.removeObject(forKey: "studyai.firestore.pendingDeletionUID")
                            let fresh = Firestore.firestore()
                            let settings = fresh.settings
                            settings.cacheSettings = MemoryCacheSettings()
                            fresh.settings = settings
                            self.operationID = nil
                            self.failedDeletionUserID = nil
                            self.finish()
                            callback.finish(.success(()))
                        }
                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
                guard self.operationID == id else { return }
                self.errorMessage = "Cache cleanup is still running. Your workspace stays closed until it finishes. If it does not recover, close and reopen the app."
                callback.finish(.failure(StudyAccessError.unavailable))
                // Keep operationID and the readiness gate closed: terminate and
                // clearPersistence cannot be cancelled by a client timeout.
            }
        }
    }

    func waitUntilReady() async throws {
        let deadline = Date().addingTimeInterval(35)
        while !isReady {
            if errorMessage != nil || Date() >= deadline { throw StudyAccessError.unavailable }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    private func finish() {
        Self.readiness.set(true)
        isReady = true
        errorMessage = nil
        NotificationCenter.default.post(name: .studyFirestorePrivacyReady, object: self)
    }

}
