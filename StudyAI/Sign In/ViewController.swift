//
//  ViewController.swift
//  StudyAI
//
//  Created by Anthony Fasano on 3/14/23.
//

import UIKit
import SwiftUI
import FirebaseAuth
import FirebaseFirestore

class ViewInitialController: UIViewController {
    
    
    @IBOutlet weak var logo: UIImageView!
    
    @IBOutlet weak var signUp: UIButton!
    
    @IBOutlet weak var signIn: UIButton!
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    
    override func viewDidLoad() {
        super.viewDidLoad()
        AIcademyTheme.applyBackground(to: view)
        Utilities.styleFillButton(signUp)
        Utilities.styleHollowButton(signIn)
        Utilities.applyHeroImage(logo)
        AIcademyTheme.styleTitle(titleLabel, size: 32)
        titleLabel.text = "Meet Carlisle"
        titleLabel.textAlignment = .center
        subtitleLabel.text = "Turn any topic into bright, interactive study material."
        subtitleLabel.font = .systemFont(ofSize: 17, weight: .medium)
        subtitleLabel.textColor = AIcademyTheme.ink.withAlphaComponent(0.78)
        subtitleLabel.numberOfLines = 0
        subtitleLabel.textAlignment = .center
        view.addSubview(titleLabel)
        view.addSubview(subtitleLabel)
        // Do any additional setup after loading the view.
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        titleLabel.frame = CGRect(x: 28, y: logo.frame.maxY + 12, width: view.bounds.width - 56, height: 44)
        subtitleLabel.frame = CGRect(x: 34, y: titleLabel.frame.maxY + 6, width: view.bounds.width - 68, height: 48)
    }
    
    @IBAction func logInOnTap(_ sender: Any) {
        performSegue(withIdentifier: "toSignIn", sender: self)
    }
    @IBAction func signUpOnTap(_ sender: Any) {
        performSegue(withIdentifier: "toSignUp", sender: self)
    }
}

@MainActor
final class AIcademyAppSession: ObservableObject {
    static let shared = AIcademyAppSession()

    enum AuthState {
        case loading
        case signedOut
        case pendingRegistration
        case signedIn
        case deletionRecovery
    }

    // Only profile fields are persisted. Passwords remain in the signup view's memory.
    struct PendingRegistration: Codable {
        var userID: String
        var firstName: String
        var lastName: String
        var email: String
        let startedAt: Date
    }

    @Published var authState: AuthState = .loading
    @Published var isPremium = false
    @Published var authError: String?
    @Published private(set) var pendingRegistration: PendingRegistration?
    @Published private(set) var isSavingProfile = false
    @Published private(set) var profileSaveError: String?

    private var lifecycleObservers: [NSObjectProtocol] = []
    private var retriedLocalCleanup = false
    private var registrationInProgress = false
    private var authListener: AuthStateDidChangeListenerHandle?
    private var profileSaveAttemptID: UUID?
    private let pendingRegistrationKey = "studyai.registration.pending."
    private let registrationDraftKey = "studyai.registration.draft"

    private init() {
        let center = NotificationCenter.default
        lifecycleObservers.append(center.addObserver(forName: .studyFirestorePrivacyReady, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.start(); self?.handleAuthState(Auth.auth().currentUser) }
        })
        for event in [Notification.Name.studyAIAccountDeletionSubmitted, .studyAIAccountDeletionAccepted] {
            lifecycleObservers.append(center.addObserver(forName: event, object: nil, queue: .main) { [weak self] notification in
                let uid = notification.userInfo?["userID"] as? String
                Task { @MainActor [weak self] in
                    guard let self, uid == Auth.auth().currentUser?.uid else { return }
                    self.registrationInProgress = false; self.profileSaveAttemptID = nil
                    self.isSavingProfile = false; self.pendingRegistration = nil
                    self.isPremium = false; UserService.reset()
                    self.authState = .loading
                }
            })
        }
        lifecycleObservers.append(center.addObserver(forName: .studyAIAccountDeletionFinished, object: nil, queue: .main) { [weak self] notification in
            let uid = notification.userInfo?["userID"] as? String
            let message = notification.userInfo?["message"] as? String
            Task { @MainActor [weak self] in
                guard let self, Auth.auth().currentUser == nil || Auth.auth().currentUser?.uid == uid else { return }
                self.handleAuthState(Auth.auth().currentUser)
                self.authError = message
            }
        })
        lifecycleObservers.append(center.addObserver(forName: .studyAIAccountDeletionRejected, object: nil, queue: .main) { [weak self] notification in
            let uid = notification.userInfo?["userID"] as? String
            Task { @MainActor [weak self] in
                guard Auth.auth().currentUser?.uid == uid else { return }
                self?.handleAuthState(Auth.auth().currentUser)
            }
        })
        start()
    }

    func start() {
        guard StudyFirestorePrivacy.shared.isReady else { return }
        if !retriedLocalCleanup {
            retriedLocalCleanup = true
            do { try AccountDeletionCoordinator.shared.resumeAllPendingLocalCleanup() }
            catch { authError = "Some deleted-account files still need local cleanup. " + error.localizedDescription }
        }
        guard authListener == nil else { return }

        authListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            guard let self else { return }
            DispatchQueue.main.async {
                self.handleAuthState(user)
            }
        }
    }

    func refreshPremium() {
        guard let userID = Auth.auth().currentUser?.uid else { return }
        IAPManager.shared.getSubscriptionStatus { [weak self] isPremium in
            DispatchQueue.main.async {
                guard Auth.auth().currentUser?.uid == userID else { return }
                self?.isPremium = isPremium
            }
        }
    }

    func signOut() {
        do {
            try Auth.auth().signOut()
            UserService.reset()
            KeychainHelper.shared.save(false, forKey: "premium")
            isPremium = false
            registrationInProgress = false
            profileSaveAttemptID = nil
            isSavingProfile = false
            profileSaveError = nil
            // Keep the UID-keyed profile so signing back in can resume setup.
            pendingRegistration = nil
            authState = .signedOut
        } catch {
            authError = "We couldn't sign you out. Please try again."
        }
    }

    func beginRegistration(firstName: String, lastName: String, email: String) {
        registrationInProgress = true
        let draft = PendingRegistration(userID: "", firstName: firstName, lastName: lastName, email: email, startedAt: Date())
        // Save before creating the Auth account to recover an interruption between
        // Auth creation and its callback. Once the UID exists, storage is keyed to it.
        if let data = try? JSONEncoder().encode(draft) {
            UserDefaults.standard.set(data, forKey: registrationDraftKey)
        }
    }

    func registrationFailed() {
        registrationInProgress = false
        UserDefaults.standard.removeObject(forKey: registrationDraftKey)
        handleAuthState(Auth.auth().currentUser)
    }

    func finishAccountCreation(for user: FirebaseAuth.User, firstName: String, lastName: String, email: String) {
        guard Auth.auth().currentUser?.uid == user.uid else {
            registrationFailed()
            return
        }
        let profile = PendingRegistration(
            userID: user.uid, firstName: firstName, lastName: lastName,
            email: user.email ?? email, startedAt: Date()
        )
        persistPendingRegistration(profile)
        pendingRegistration = profile
        registrationInProgress = false
        authState = .pendingRegistration
        savePendingProfile(firstName: firstName, lastName: lastName)
    }

    func savePendingProfile(firstName: String, lastName: String) {
        guard !isSavingProfile, var profile = pendingRegistration,
              let user = Auth.auth().currentUser, user.uid == profile.userID else { return }
        let trimmedFirst = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLast = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedFirst.isEmpty, !trimmedLast.isEmpty else {
            profileSaveError = "Please enter your first and last name."
            return
        }
        profile.firstName = trimmedFirst
        profile.lastName = trimmedLast
        persistPendingRegistration(profile)
        pendingRegistration = profile
        profileSaveError = nil
        isSavingProfile = true
        let attemptID = UUID()
        profileSaveAttemptID = attemptID
        let userID = profile.userID

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let usageDate = formatter.string(from: Date())
        let savedFirstName = profile.firstName
        let savedLastName = profile.lastName
        let savedEmail = profile.email

        // Release progress if the server takes too long. A late success is accepted
        // only for this attempt and account; retry and sign-out invalidate the attempt.
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            guard let self, self.profileSaveAttemptID == attemptID,
                  Auth.auth().currentUser?.uid == userID,
                  self.pendingRegistration?.userID == userID,
                  self.isSavingProfile else { return }
            self.isSavingProfile = false
            self.profileSaveError = "Your account is created. We're still waiting to save your profile. Check your connection and retry, or sign out and finish later."
        }

        do {
        try StudyFirestorePrivacy.withDatabase { database in
        let document = database.collection("users").document(userID)
        database.runTransaction({ transaction, errorPointer -> Any? in
            let snapshot: DocumentSnapshot
            do {
                guard StudyFirestorePrivacy.mayAccessFirestore, Auth.auth().currentUser?.uid == userID else { throw StudyAIRequestError.accountChanged }
                snapshot = try transaction.getDocument(document)
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
            // A prior attempt may have succeeded before the app closed. Never
            // replace subscription or usage values when finishing an existing profile.
            let userData = Self.registrationProfileData(
                firstName: savedFirstName, lastName: savedLastName, email: savedEmail,
                userID: userID, profileExists: snapshot.exists, dailyUsageDate: usageDate
            )
            transaction.setData(userData, forDocument: document, merge: true)
            return nil
        }) { [weak self] _, error in
            DispatchQueue.main.async {
                guard let self, self.profileSaveAttemptID == attemptID,
                      Auth.auth().currentUser?.uid == userID,
                      self.pendingRegistration?.userID == userID else { return }
                self.isSavingProfile = false
                if let error {
                    self.profileSaveError = "Your account is created, but your profile couldn't be saved. Please retry. " + error.localizedDescription
                    return
                }
                self.profileSaveAttemptID = nil
                self.profileSaveError = nil
                UserDefaults.standard.removeObject(forKey: self.pendingRegistrationKey + userID)
                self.pendingRegistration = nil
                user.sendEmailVerification(completion: nil)
                self.handleAuthState(user)
            }
        }
        }
        } catch {
            isSavingProfile = false
            profileSaveAttemptID = nil
            profileSaveError = "Your account is created, but local cleanup must finish before your profile can be saved."
        }
    }

    nonisolated static func registrationProfileData(
        firstName: String, lastName: String, email: String, userID: String,
        profileExists: Bool, dailyUsageDate: String
    ) -> [String: Any] {
        var data: [String: Any] = [
            "firstName": firstName, "lastName": lastName, "email": email, "uid": userID
        ]
        guard !profileExists else { return data }
        data.merge([
            "stripeID": "", "subscribed": false,
            "subscriptionStatus": "free", "plan": "free", "tokensRemaining": 0,
            "tokensMonthly": 0, "receivedTokens": true,
            "dailyUsageDate": dailyUsageDate, "dailyGenerationCount": 0, "dailyGrammarCount": 0
        ]) { _, newValue in newValue }
        return data
    }

    private func persistPendingRegistration(_ profile: PendingRegistration) {
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: pendingRegistrationKey + profile.userID)
            UserDefaults.standard.removeObject(forKey: registrationDraftKey)
        }
    }

    private func recoverPendingRegistration(for user: FirebaseAuth.User) -> PendingRegistration? {
        if let data = UserDefaults.standard.data(forKey: pendingRegistrationKey + user.uid),
           let profile = try? JSONDecoder().decode(PendingRegistration.self, from: data),
           profile.userID == user.uid {
            return profile
        }
        if let data = UserDefaults.standard.data(forKey: registrationDraftKey),
           var draft = try? JSONDecoder().decode(PendingRegistration.self, from: data),
           draft.email.caseInsensitiveCompare(user.email ?? "") == .orderedSame,
           let createdAt = user.metadata.creationDate,
           createdAt >= draft.startedAt.addingTimeInterval(-60) {
            // The date check keeps an abandoned draft from resetting an older account.
            draft.userID = user.uid
            draft.email = user.email ?? draft.email
            persistPendingRegistration(draft)
            return draft
        }
        return nil
    }

    private func handleAuthState(_ user: FirebaseAuth.User?) {
        guard !registrationInProgress else { return }
        guard user?.uid == Auth.auth().currentUser?.uid else { return }
        guard StudyFirestorePrivacy.shared.isReady else { authState = .loading; return }
        guard let user else {
            UserService.reset()
            isPremium = false
            profileSaveAttemptID = nil
            isSavingProfile = false
            pendingRegistration = nil
            authState = .signedOut
            return
        }

        if AccountDeletionCoordinator.shared.isDeletionPending(userID: user.uid) {
            UserService.reset()
            isPremium = false
            if AccountDeletionCoordinator.shared.isRunning(userID: user.uid) { authState = .loading; return }
            if AccountDeletionCoordinator.shared.isDeletionServerConfirmed(userID: user.uid) {
                do { try AccountDeletionCoordinator.shared.erasePendingLocalData(userID: user.uid) }
                catch { authError = "Account deletion is underway, but some local files could not be removed. " + error.localizedDescription }
                signOut()
            } else { authState = .deletionRecovery }
            return
        }

        if let profile = recoverPendingRegistration(for: user) {
            pendingRegistration = profile
            isPremium = false
            authState = .pendingRegistration
            return
        }
        UserService.getCurrentUser()
        refreshPremium()
        authState = .signedIn
    }
}

struct AIcademyRootView: View {
    @StateObject private var session = AIcademyAppSession.shared
    @StateObject private var privacy = StudyFirestorePrivacy.shared

    var body: some View {
        Group {
            if !privacy.isReady {
                VStack(spacing: 20) {
                    if let message = privacy.errorMessage {
                        Text("Finish local cleanup").font(.title2.bold())
                        Text(message).multilineTextAlignment(.center)
                        Button("Retry local cleanup") { privacy.retryCleanup() }.buttonStyle(AIcademyFilledButtonStyle()).disabled(!privacy.canRetryCleanup)
                        if Auth.auth().currentUser != nil, privacy.canRetryCleanup {
                            Button("Sign out to finish cleanup") {
                                do { try Auth.auth().signOut(); UserService.reset(); privacy.retryCleanup() }
                                catch { session.authError = error.localizedDescription }
                            }
                        }
                    } else { ProgressView("Preparing your private workspace…") }
                }.padding(24)
            } else {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--preview-source-study") {
                SourceStudyView(previewSelection: SourceStudySelection(subject: "Science", field: "Biology", courseID: "ap-biology"))
            }
            else if ProcessInfo.processInfo.arguments.contains("--preview-saved-source-study") { SourceStudySavedPreview() }
            else if ProcessInfo.processInfo.arguments.contains("--preview-free-response-coach") { FreeResponseCoachView(previewCourseID: "ap-biology") }
            else if ProcessInfo.processInfo.arguments.contains("--preview-shared-packs") { SharedStudyPacksPreviewView() }
            else if ProcessInfo.processInfo.arguments.contains("--preview-public-library") {
                PublicStudyLibraryView(store: PublicStudyLibraryPreview.store(), isPreview: true)
            }
            else if ProcessInfo.processInfo.arguments.contains("--preview-progress") { StudyProgressHubView() }
            else if ProcessInfo.processInfo.arguments.contains("--preview-test-prep") {
                SourceStudyView(previewSelection: SourceStudySelection(subject: "Science", field: "Biology", courseID: "ap-biology"), prepMode: true)
            }
            else if ProcessInfo.processInfo.arguments.contains("--preview-material-chat") { MaterialChatPreviewView() }
            else { mainContent }
            #else
            mainContent
            #endif
            }
        }
        .environmentObject(session)
        .alert("Account", isPresented: Binding(
            get: { session.authError != nil },
            set: { if !$0 { session.authError = nil } }
        )) { Button("OK") { session.authError = nil } } message: {
            Text(session.authError ?? "")
        }
    }

    @ViewBuilder private var mainContent: some View {
        if Self.previewShell { AIcademyMainShellView() }
        else {
            switch session.authState {
            case .loading: AIcademyLoadingView()
            case .signedOut: AIcademyAuthRootView()
            case .pendingRegistration:
                NavigationView { AIcademySignUpView() }.navigationViewStyle(.stack)
            case .signedIn: AIcademyMainShellView()
            case .deletionRecovery:
                VStack(spacing: 20) {
                    Text("Finish account deletion").font(.title2.bold())
                    Text("Your earlier deletion request was not confirmed. Your workspace stays closed while you finish or check the request. Deleting this account does not cancel an Apple subscription.").multilineTextAlignment(.center)
                    Button("Retry account deletion", role: .destructive) {
                        guard let uid = Auth.auth().currentUser?.uid else { return }
                        session.authState = .loading
                        Task {
                            do { let outcome = try await AccountDeletionCoordinator.shared.delete(userID: uid); session.authError = outcome.message }
                            catch { session.authState = .deletionRecovery; session.authError = error.localizedDescription }
                        }
                    }.buttonStyle(AIcademyFilledButtonStyle())
                    Link("Manage Apple subscription", destination: URL(string: "https://apps.apple.com/account/subscriptions")!)
                    Button("Sign out") { session.signOut() }
                }.padding(24)
            }
        }
    }

    private static var previewShell: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--preview-study-shell")
        #else
        false
        #endif
    }
}

struct AIcademyLoadingView: View {
    var body: some View {
        ZStack {
            AIcademySwiftUIBackground()

            VStack(spacing: 22) {
                AIcademyCarlisleMark(size: 128)
                ProgressView()
                    .tint(Color(uiColor: AIcademyTheme.ink))
                Text("Loading AIcademy")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(Color(uiColor: AIcademyTheme.ink))
            }
            .padding(32)
        }
    }
}

struct AIcademyAuthRootView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showingSample = false
    @State private var showingAPLibrary = false

    var body: some View {
        NavigationView {
            ZStack {
                AIcademySwiftUIBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        brandHeader.padding(.top, 14)

                        VStack(alignment: .leading, spacing: 16) {
                            if dynamicTypeSize.isAccessibilitySize {
                                heroTitle
                            } else {
                                HStack(alignment: .center, spacing: 12) {
                                    heroTitle
                                    Spacer(minLength: 0)
                                    StudyBuddyBadge(size: 100).accessibilityHidden(true)
                                }
                            }
                            Text("Meet Carlisle, your AP study sidekick. Practice your reasoning, tackle a tricky unit, and build a library with your classmates.")
                                .font(.body).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        VStack(alignment: .leading, spacing: 18) {
                            sampleHeader
                            Text("Give your brain a little warm-up.")
                                .font(.system(.title2, design: .rounded).weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                            Text("8 Biology cards. A couple of minutes. Let’s see what sticks.")
                                .font(.subheadline).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Button { showingSample = true } label: {
                                HStack {
                                    Text("Try a sample")
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer()
                                    if !dynamicTypeSize.isAccessibilitySize {
                                        Image(systemName: "arrow.right").accessibilityHidden(true)
                                    }
                                }
                            }
                            .buttonStyle(AIcademyFilledButtonStyle(fillColor: AIcademyTheme.cyan))
                            .accessibilityIdentifier("trySample")
                            Text("No account needed · Works offline")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(24)
                        .background(Color(red: 0.89, green: 0.97, blue: 0.93))
                        .clipShape(RoundedRectangle(cornerRadius: 24))
                        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color(uiColor: AIcademyTheme.border)))

                        Button { showingAPLibrary = true } label: {
                            Group {
                                if dynamicTypeSize.isAccessibilitySize { Text("Explore AP starter decks") }
                                else { Label("Explore AP starter decks", systemImage: "graduationcap.fill") }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(AIcademyOutlineButtonStyle())
                        .accessibilityIdentifier("exploreAPLibrary")

                        VStack(spacing: 14) {
                            NavigationLink { AIcademySignUpView() } label: {
                                Text("Create a free account")
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(AIcademyFilledButtonStyle())
                            signInPrompt.font(.subheadline)
                            Text("Save your work and create study material for your own subjects.")
                                .font(.caption).foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .frame(maxWidth: 560)
                    .padding(24)
                    .frame(maxWidth: .infinity)
                }
            }
            .foregroundStyle(Color(uiColor: AIcademyTheme.ink))
            .navigationBarHidden(true)
            .sheet(isPresented: $showingSample) { StudyPracticeSessionView() }
            .sheet(isPresented: $showingAPLibrary) {
                NavigationView {
                    APStarterLibraryView()
                        .navigationTitle("AP library").navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { showingAPLibrary = false } } }
                }.navigationViewStyle(.stack)
            }
        }
        .navigationViewStyle(.stack)
        .tint(Color(uiColor: AIcademyTheme.cyan))
    }

    @ViewBuilder private var brandHeader: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                Text("AIcademy").font(.title3.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                curiosityBadge
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: 10) {
                Image(systemName: "book.closed.fill")
                    .foregroundStyle(Color(uiColor: AIcademyTheme.cyan))
                    .accessibilityHidden(true)
                Text("AIcademy").font(.title3.weight(.bold))
                Spacer()
                curiosityBadge
            }
        }
    }

    private var curiosityBadge: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize { Text("Stay curious") }
            else { Label("Stay curious", systemImage: "sparkles") }
        }
        .font(.caption.weight(.bold))
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color(red: 1, green: 0.91, blue: 0.65))
        .clipShape(RoundedRectangle(cornerRadius: dynamicTypeSize.isAccessibilitySize ? 16 : 100))
    }

    private var heroTitle: some View {
        Text("Big AP goals.\nLittle study wins.")
            .font(.system(.largeTitle, design: .rounded).weight(.heavy))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var sampleHeader: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                Text("YOUR FIRST SMALL WIN").font(.caption.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                Text("2 min").font(.caption.weight(.semibold))
            }
        } else {
            HStack {
                Label("YOUR FIRST SMALL WIN", systemImage: "sparkles").font(.caption.weight(.bold))
                Spacer()
                Text("2 min").font(.caption.weight(.semibold))
            }
        }
    }

    @ViewBuilder private var signInPrompt: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 8) {
                Text("Already have an account?").foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                signInLink
            }
        } else {
            HStack(spacing: 5) {
                Text("Already have an account?").foregroundStyle(.secondary)
                signInLink
            }
        }
    }

    private var signInLink: some View {
        NavigationLink("Sign in") { AIcademyLoginView() }
            .font(.subheadline.weight(.bold))
            .accessibilityIdentifier("signInLink")
    }
}

struct AIcademyLoginView: View {
    @EnvironmentObject private var session: AIcademyAppSession
    @State private var email = ""
    @State private var password = ""
    @State private var errorMessage = ""
    @State private var isLoading = false
    @State private var showingResetConfirmation = false

    var body: some View {
        ZStack {
            AIcademySwiftUIBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    AIcademyCarlisleMark(size: 120)

                    AIcademyAuthCard(title: "Welcome back", subtitle: "Sign in to open your study workspace and restore Premium access.") {
                        VStack(spacing: 14) {
                            AIcademyTextField(title: "Email", text: $email, keyboardType: .emailAddress, autocapitalization: .never)
                            AIcademySecureField(title: "Password", text: $password)

                            if !errorMessage.isEmpty {
                                Text(errorMessage)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Color(uiColor: AIcademyTheme.magenta))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            Button("Sign In") {
                                signIn()
                            }
                            .buttonStyle(AIcademyFilledButtonStyle())
                            .disabled(isLoading)

                            Button("Send Password Reset") {
                                sendPasswordReset()
                            }
                            .buttonStyle(AIcademyOutlineButtonStyle())
                            .disabled(isLoading)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.vertical, 30)
            }
        }
        .navigationTitle("Sign In")
        .navigationBarBackButtonHidden(isLoading)
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if isLoading {
                AIcademyBlockingProgressView(title: "Signing in")
            }
        }
        .alert("Password Reset Email Sent", isPresented: $showingResetConfirmation) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Please check your email for a password reset link.")
        }
        .onAppear {
            session.refreshPremium()
        }
    }

    private func signIn() {
        guard !isLoading else { return }
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPassword = password

        guard !trimmedEmail.isEmpty, !trimmedPassword.isEmpty else {
            errorMessage = "Please enter email and password."
            return
        }

        errorMessage = ""
        isLoading = true

        Auth.auth().signIn(withEmail: trimmedEmail, password: trimmedPassword) { _, error in
            DispatchQueue.main.async {
                isLoading = false
                if let error {
                    errorMessage = error.localizedDescription
                    return
                }

                UserService.getCurrentUser()
                session.refreshPremium()
            }
        }
    }

    private func sendPasswordReset() {
        guard !isLoading else { return }
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedEmail.isEmpty else {
            errorMessage = "Please enter your email address first."
            return
        }

        errorMessage = ""
        isLoading = true

        Auth.auth().sendPasswordReset(withEmail: trimmedEmail) { error in
            DispatchQueue.main.async {
                isLoading = false
                if let error {
                    errorMessage = error.localizedDescription
                } else {
                    showingResetConfirmation = true
                }
            }
        }
    }
}

struct AIcademySignUpView: View {
    @EnvironmentObject private var session: AIcademyAppSession
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var errorMessage = ""
    @State private var isLoading = false

    private var isFinishingProfile: Bool { session.pendingRegistration != nil }
    private var hasPasswordNumber: Bool { password.rangeOfCharacter(from: .decimalDigits) != nil }
    private var hasPasswordSymbol: Bool {
        password.rangeOfCharacter(from: CharacterSet.punctuationCharacters.union(.symbols)) != nil
    }

    var body: some View {
        ZStack {
            AIcademySwiftUIBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    AIcademyCarlisleMark(size: 120)

                    AIcademyAuthCard(
                        title: isFinishingProfile ? "Finish your profile" : "Create your AIcademy account",
                        subtitle: isFinishingProfile
                            ? "Your account is created. Save your name to finish setting up your study space."
                            : "Start on the free plan and upgrade to Premium whenever you need fuller daily access."
                    ) {
                        VStack(spacing: 14) {
                            AIcademyTextField(title: "First name", text: $firstName, autocapitalization: .words)
                                .disabled(session.isSavingProfile)
                            AIcademyTextField(title: "Last name", text: $lastName, autocapitalization: .words)
                                .disabled(session.isSavingProfile)
                            AIcademyTextField(title: "Email", text: $email, keyboardType: .emailAddress, autocapitalization: .never)
                                .disabled(isFinishingProfile)

                            if !isFinishingProfile {
                                AIcademySecureField(title: "Password", text: $password)
                                AIcademySecureField(title: "Confirm password", text: $confirmPassword)

                                VStack(alignment: .leading, spacing: 6) {
                                    AIcademyRequirementRow(text: "At least 8 characters", isMet: password.count >= 8)
                                    AIcademyRequirementRow(text: "At least 1 number", isMet: hasPasswordNumber)
                                    AIcademyRequirementRow(text: "At least 1 special character", isMet: hasPasswordSymbol)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 2)
                            }

                            if let message = isFinishingProfile ? session.profileSaveError : (errorMessage.isEmpty ? nil : errorMessage) {
                                Text(message)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Color(uiColor: AIcademyTheme.magenta))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            if session.isSavingProfile {
                                ProgressView("Saving your profile…")
                                    .font(.subheadline)
                                    .frame(maxWidth: .infinity)
                            }

                            Button(isFinishingProfile ? "Retry saving profile" : "Create Account") {
                                if isFinishingProfile {
                                    session.savePendingProfile(firstName: firstName, lastName: lastName)
                                } else {
                                    createAccount()
                                }
                            }
                            .buttonStyle(AIcademyFilledButtonStyle())
                            .disabled(isLoading || session.isSavingProfile)

                            if isFinishingProfile {
                                Button("Sign out for now") { session.signOut() }
                                    .buttonStyle(AIcademyOutlineButtonStyle())
                                Text("You can sign back in to finish. Your email and password are already set.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.vertical, 30)
            }
        }
        .navigationBarBackButtonHidden(isFinishingProfile || isLoading)
        .navigationTitle(isFinishingProfile ? "Finish setup" : "Create Account")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if isLoading {
                AIcademyBlockingProgressView(title: "Creating account")
            }
        }
        .onAppear {
            if let profile = session.pendingRegistration {
                firstName = profile.firstName
                lastName = profile.lastName
                email = profile.email
            }
        }
    }

    private func createAccount() {
        guard !isLoading else { return }
        let trimmedFirst = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLast = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPassword = password
        let trimmedConfirmation = confirmPassword

        guard !trimmedFirst.isEmpty, !trimmedLast.isEmpty, !trimmedEmail.isEmpty, !trimmedPassword.isEmpty, !trimmedConfirmation.isEmpty else {
            errorMessage = "Please fill in all fields."
            return
        }

        guard trimmedPassword.count >= 8, hasPasswordNumber, hasPasswordSymbol else {
            errorMessage = "Please use at least 8 characters, a number, and a special character."
            return
        }

        guard trimmedPassword == trimmedConfirmation else {
            errorMessage = "Passwords do not match."
            return
        }

        errorMessage = ""
        isLoading = true

        session.beginRegistration(firstName: trimmedFirst, lastName: trimmedLast, email: trimmedEmail)
        Auth.auth().createUser(withEmail: trimmedEmail, password: trimmedPassword) { result, error in
            if let error {
                DispatchQueue.main.async {
                    isLoading = false
                    session.registrationFailed()
                    errorMessage = error.localizedDescription
                }
                return
            }

            guard let user = result?.user else {
                DispatchQueue.main.async {
                    isLoading = false
                    session.registrationFailed()
                    errorMessage = "Unable to create your account right now."
                }
                return
            }

            DispatchQueue.main.async {
                isLoading = false
                password = ""
                confirmPassword = ""
                session.finishAccountCreation(for: user, firstName: trimmedFirst, lastName: trimmedLast, email: trimmedEmail)
            }
        }
    }
}

struct AIcademyMainShellView: View {
    @EnvironmentObject private var session: AIcademyAppSession
    @State private var selectedTab = AIcademyShellTab.study
    @State private var modalRoute: AIcademyShellModalRoute?
    @State private var showingPaywall = false
    @State private var keyboardIsVisible = false

    var body: some View {
        VStack(spacing: 0) {
            AIcademyShellHeaderCard(
                selectedTab: selectedTab, isPremium: session.isPremium,
                openHelp: { modalRoute = .help },
                openGrammar: { modalRoute = .grammar },
                openPaywall: { showingPaywall = true }
            )
            selectedContent.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(AIcademySwiftUIBackground())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !keyboardIsVisible {
                AIcademyShellTabBar(selectedTab: $selectedTab)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardIsVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardIsVisible = false
        }
        .sheet(item: $modalRoute) { route in
            AIcademySheetNavigationContainer(identifier: route.identifier, title: route.title)
        }
        .sheet(isPresented: $showingPaywall, onDismiss: {
            // The sheet can finish a verified purchase or restore without this
            // view appearing again. Refresh through the current UID's server check.
            session.refreshPremium()
        }) {
            AIcademyStandaloneNavigationContainer(title: "Premium") {
                let controller = PayWallViewController()
                controller.segueID = nil
                return controller
            }
        }
        .onAppear { session.refreshPremium() }
    }

    @ViewBuilder private var selectedContent: some View {
        switch selectedTab {
        case .study: APStudyHomeView()
        case .history: APLibraryHubView()
        case .profile: AIcademyProfileHubView()
        }
    }
}

private struct AIcademySubjectLane: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let accent: UIColor
    let fields: [String]
}

private enum AIcademyCatalog {
    static let subjects: [AIcademySubjectLane] = [
        AIcademySubjectLane(
            id: "Math",
            title: "Math",
            subtitle: "Problem sets, guided steps, and clearer explanations for quantitative work.",
            symbol: "function",
            accent: UIColor(red: 0, green: 71 / 255, blue: 171 / 255, alpha: 1),
            fields: ["Algebra", "Geometry", "Trigonometry", "Calculus", "Statistics and Probability"]
        ),
        AIcademySubjectLane(
            id: "Science",
            title: "Science",
            subtitle: "Concept review, vocab, and practice across the core sciences.",
            symbol: "atom",
            accent: UIColor(red: 0, green: 204 / 255, blue: 102 / 255, alpha: 1),
            fields: ["Biology", "Chemistry", "Physics", "Earth Science", "Environmental Science"]
        ),
        AIcademySubjectLane(
            id: "Social Sciences",
            title: "Social Sciences",
            subtitle: "Economics, psychology, government, and geography in one lane.",
            symbol: "globe.americas.fill",
            accent: UIColor(red: 178 / 255, green: 102 / 255, blue: 1, alpha: 1),
            fields: ["Macroeconomics", "Microeconomics", "Psychology", "Government", "Geography"]
        ),
        AIcademySubjectLane(
            id: "English",
            title: "English",
            subtitle: "Essay prompts, reading support, and writing help.",
            symbol: "text.book.closed.fill",
            accent: UIColor(red: 253 / 255, green: 229 / 255, blue: 65 / 255, alpha: 1),
            fields: ["Poetry", "Essays", "Grammar"]
        ),
        AIcademySubjectLane(
            id: "History",
            title: "History",
            subtitle: "Timeline-based review, essay work, and multi-choice practice.",
            symbol: "building.columns.fill",
            accent: UIColor(red: 1, green: 128 / 255, blue: 0, alpha: 1),
            fields: ["US History", "European History", "World History", "Art History"]
        ),
        AIcademySubjectLane(
            id: "Foreign Languages", title: "Foreign Languages",
            subtitle: "Build vocabulary and practice a new language.",
            symbol: "character.bubble", accent: AIcademyTheme.cyan,
            fields: ["Spanish", "French", "Japanese", "Chinese", "German", "Korean"]
        )
    ]

    static func subject(id: String?) -> AIcademySubjectLane? {
        subjects.first { $0.id == id }
    }
}

private struct AIcademyStudyRoute: Identifiable {
    enum Kind {
        case generator
        case grammar
    }

    let kind: Kind
    let subject: AIcademySubjectLane
    let field: String
    var topic: String = ""

    var id: String {
        "\(subject.id)-\(field)-\(kind == .grammar ? "grammar" : "generator")"
    }
}

private struct AIcademyHistoryRoute: Identifiable {
    let subject: AIcademySubjectLane
    let field: String

    var id: String {
        "\(subject.id)-\(field)"
    }
}

struct AIcademyStudyHubView: View {
    @State private var selectedSubjectID = "Math"
    @State private var selectedField = "Algebra"
    @State private var topic = ""
    @FocusState private var topicIsFocused: Bool
    @State private var activeRoute: AIcademyStudyRoute?
    @State private var showingSample = false
    @State private var showingSourceImport = false

    private var selectedSubject: AIcademySubjectLane {
        AIcademyCatalog.subject(id: selectedSubjectID) ?? AIcademyCatalog.subjects[0]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        Text("Let’s make\nsomething click.")
                            .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        StudyBuddyBadge(size: 82)
                    }
                    Text("Pick a topic. Bring your curiosity.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 20) {
                    Label("CREATE STUDY MATERIAL", systemImage: "square.and.pencil")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(uiColor: AIcademyTheme.cyan))
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("SUBJECT", systemImage: selectedSubject.symbol)
                                .font(.caption2.weight(.bold))
                            Picker("Subject", selection: $selectedSubjectID) {
                                ForEach(AIcademyCatalog.subjects) { subject in
                                    Text(subject.title).tag(subject.id)
                                }
                            }
                            .accessibilityIdentifier("subjectPicker")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                        .background(Color(red: 0.93, green: 0.90, blue: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        VStack(alignment: .leading, spacing: 8) {
                            Label("FOCUS", systemImage: "scope").font(.caption2.weight(.bold))
                            Picker("Focus", selection: $selectedField) {
                                ForEach(selectedSubject.fields, id: \.self) { field in
                                    Text(field).tag(field)
                                }
                            }
                            .accessibilityIdentifier("fieldPicker")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                        .background(Color(red: 1, green: 0.93, blue: 0.85))
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                    .pickerStyle(.menu)
                    .tint(Color(uiColor: AIcademyTheme.ink))

                    if selectedField != "Grammar" {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your topic").font(.subheadline.weight(.semibold))
                        TextField("e.g. Solving quadratic equations", text: $topic)
                            .font(.body).padding(16)
                            .background(Color(uiColor: AIcademyTheme.softSurface))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .accessibilityIdentifier("studyTopic")
                            .focused($topicIsFocused)
                            .submitLabel(.done)
                            .onSubmit { topicIsFocused = false }
                        Text("Optional — you can add details on the next screen.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    }
                    Button {
                        topicIsFocused = false
                        activeRoute = AIcademyStudyRoute(
                            kind: selectedField == "Grammar" ? .grammar : .generator,
                            subject: selectedSubject, field: selectedField,
                            topic: topic.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                    } label: {
                        HStack {
                            Text(selectedField == "Grammar" ? "Get writing help" : "Create study material")
                            Spacer()
                            Image(systemName: "arrow.right")
                        }
                    }
                    .buttonStyle(AIcademyFilledButtonStyle(fillColor: AIcademyTheme.cyan))
                    .accessibilityIdentifier("createStudyMaterial")
                    Button { topicIsFocused = false; showingSourceImport = true } label: {
                        Label("Use photos or notes", systemImage: "photo.on.rectangle.angled").frame(maxWidth: .infinity, minHeight: 44)
                    }.font(.subheadline.weight(.bold)).accessibilityIdentifier("study.importSource")
                    Text(selectedField == "Grammar" ? "Paste your writing on the next screen for grammar help." : "Choose a quiz, flashcards, or a study guide next.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(22).background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color(uiColor: AIcademyTheme.border)))

                VStack(alignment: .leading, spacing: 12) {
                    Text("A little practice, a little progress").font(.system(.title3, design: .rounded).weight(.bold))
                    Button { showingSample = true } label: {
                        HStack(spacing: 16) {
                            Image(systemName: "leaf.fill")
                                .font(.title2).padding(16)
                                .background(Color(uiColor: AIcademyTheme.cyan).opacity(0.10))
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Cell biology essentials").font(.headline)
                                Text("8 sample cards · Works offline").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.right")
                        }
                        .foregroundStyle(Color(uiColor: AIcademyTheme.ink))
                        .padding(18).background(Color(red: 0.89, green: 0.97, blue: 0.93))
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                    }.buttonStyle(.plain)
                }
                Text("Study tip: try recalling an answer before you reveal it.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: 640).padding(24).frame(maxWidth: .infinity)
        }
        .foregroundStyle(Color(uiColor: AIcademyTheme.ink))
        .onChange(of: selectedSubjectID) { _ in selectedField = selectedSubject.fields[0] }
        .sheet(isPresented: $showingSample) { StudyPracticeSessionView() }
        .sheet(isPresented: $showingSourceImport) {
            SourceStudyView(selection: SourceStudySelection(subject: selectedSubject.title, field: selectedField))
        }
        .sheet(item: $activeRoute) { route in
            AIcademyStandaloneNavigationContainer(title: route.field) {
                let storyboard = UIStoryboard(name: "Main", bundle: nil)
                switch route.kind {
                case .generator:
                    guard let controller = storyboard.instantiateViewController(withIdentifier: "generatorVC") as? MainViewController else {
                        return UIViewController()
                    }
                    controller.subject = route.subject.title
                    controller.field = route.field
                    controller.uiColor = AIcademyTheme.cyan
                    controller.initialTopic = route.topic
                    return controller
                case .grammar:
                    return storyboard.instantiateViewController(withIdentifier: "grammarVC")
                }
            }
        }
    }
}

struct AIcademyHistoryHubView: View {
    @State private var showingProgress = false
    @State private var activeRoute: AIcademyHistoryRoute?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                AIcademySurfaceCard(tint: AIcademyTheme.orange) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .center, spacing: 14) {
                            AIcademyCarlisleMark(size: 82)

                            VStack(alignment: .leading, spacing: 6) {
                                Text("Past Questions")
                                    .font(.system(size: 28, weight: .black))
                                    .foregroundStyle(Color(uiColor: AIcademyTheme.ink))

                                Text("Your saved quizzes, flashcards, and notes, ready for another look.")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Color(uiColor: AIcademyTheme.ink).opacity(0.72))
                            }

                            Spacer(minLength: 0)
                        }

                        Text("Choose a subject below to revisit your work.")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color(uiColor: AIcademyTheme.ink).opacity(0.64))
                    }
                }

                Button { showingProgress = true } label: {
                    Label("My progress & offline study sets", systemImage: "arrow.down.circle.fill").frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(AIcademyFilledButtonStyle()).accessibilityIdentifier("history.progress")
                .sheet(isPresented: $showingProgress) { StudyProgressHubView() }

                ForEach(AIcademyCatalog.subjects) { subject in
                    AIcademySurfaceCard(tint: subject.accent) {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 12) {
                                Image(systemName: subject.symbol)
                                    .font(.system(size: 20, weight: .black))
                                    .foregroundStyle(Color(uiColor: subject.accent))

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(subject.title)
                                        .font(.system(size: 22, weight: .black))
                                        .foregroundStyle(Color(uiColor: AIcademyTheme.ink))

                                    Text(subject.subtitle)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(Color(uiColor: AIcademyTheme.ink).opacity(0.66))
                                }

                                Spacer(minLength: 0)
                            }

                            VStack(spacing: 10) {
                                ForEach(subject.fields, id: \.self) { field in
                                    Button {
                                        activeRoute = AIcademyHistoryRoute(subject: subject, field: field)
                                    } label: {
                                        HStack {
                                            Text(field)
                                                .font(.system(size: 16, weight: .heavy))
                                                .foregroundStyle(Color(uiColor: AIcademyTheme.ink))
                                            Spacer(minLength: 8)
                                            Image(systemName: "clock.arrow.circlepath")
                                                .font(.system(size: 18, weight: .black))
                                                .foregroundStyle(Color(uiColor: subject.accent))
                                        }
                                        .padding(16)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color(uiColor: AIcademyTheme.softSurface))
                                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                                .stroke(Color(uiColor: subject.accent).opacity(0.28), lineWidth: 2)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .padding(18)
            .padding(.bottom, 24)
        }
        .background(Color.clear)
        .sheet(item: $activeRoute) { route in
            AIcademyStandaloneNavigationContainer(title: route.field) {
                let storyboard = UIStoryboard(name: "Main", bundle: nil)
                guard let controller = storyboard.instantiateViewController(withIdentifier: "historyListVC") as? PastDocumentListViewController else {
                    return UIViewController()
                }
                controller.subject = route.subject.title
                controller.field = route.field
                return controller
            }
        }
    }
}

enum AIcademyShellModalRoute: String, Identifiable {
    case grammar
    case help

    var id: String { rawValue }

    var identifier: String {
        switch self {
        case .grammar:
            return "grammarVC"
        case .help:
            return "helpVC"
        }
    }

    var title: String {
        switch self {
        case .grammar:
            return "Grammar"
        case .help:
            return "Help"
        }
    }
}

enum AIcademyShellTab: Hashable {
    case study
    case history
    case profile

    var title: String {
        switch self {
        case .study:
            return "AP Study"
        case .history:
            return "Study Libraries"
        case .profile:
            return "Profile"
        }
    }

    var subtitle: String {
        switch self {
        case .study:
            return "Practice your AP course, one study win at a time."
        case .history:
            return "AP starter decks, classmate libraries, and your saved work."
        case .profile:
            return "Manage your account, Premium access, and support links in one place."
        }
    }

    var symbol: String {
        switch self {
        case .study:
            return "books.vertical.fill"
        case .history:
            return "books.vertical"
        case .profile:
            return "person.crop.circle.fill"
        }
    }

    var accent: UIColor {
        switch self {
        case .study:
            return AIcademyTheme.cyan
        case .history:
            return AIcademyTheme.orange
        case .profile:
            return AIcademyTheme.magenta
        }
    }
}

struct AIcademyShellHeaderCard: View {
    let selectedTab: AIcademyShellTab
    let isPremium: Bool
    let openHelp: () -> Void
    let openGrammar: () -> Void
    let openPaywall: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "book.closed.fill")
                .foregroundStyle(Color(uiColor: AIcademyTheme.cyan))
            Text("AIcademy").font(.title3.weight(.bold))
            Spacer()
            if isPremium {
                AIcademyPlanPill(isPremium: true)
            } else {
                Button("Explore Premium", action: openPaywall).font(.caption.weight(.semibold))
                    .foregroundStyle(Color(uiColor: AIcademyTheme.cyan))
                    .padding(.vertical, 12)
            }
            Menu {
                Button("Writing help", systemImage: "pencil", action: openGrammar)
                Button("Help and support", systemImage: "questionmark.circle", action: openHelp)
            } label: {
                Image(systemName: "ellipsis.circle").font(.title3).frame(width: 44, height: 44)
            }.accessibilityLabel("More study tools")
        }
        .foregroundStyle(Color(uiColor: AIcademyTheme.ink))
        .padding(.horizontal, 24).padding(.vertical, 6)
        .background(Color.white)
    }
}

struct AIcademyPlanPill: View {
    let isPremium: Bool

    var body: some View {
        Text(isPremium ? "Premium" : "Free")
            .font(.system(size: 12, weight: .black))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(uiColor: isPremium ? AIcademyTheme.cyan : AIcademyTheme.ink))
            .clipShape(Capsule())
    }
}

struct AIcademyShellTabBar: View {
    @Binding var selectedTab: AIcademyShellTab

    var body: some View {
        HStack(spacing: 8) {
            ForEach([AIcademyShellTab.study, .history, .profile], id: \.self) { tab in
                Button { selectedTab = tab } label: {
                    VStack(spacing: 5) {
                        Image(systemName: tab.symbol).font(.system(size: 19, weight: .semibold))
                        Text(tab == .study ? "Study" : tab == .history ? "Library" : "Account")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(Color(uiColor: selectedTab == tab ? AIcademyTheme.cyan : AIcademyTheme.ink.withAlphaComponent(0.5)))
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(selectedTab == tab ? Color(uiColor: AIcademyTheme.cyan).opacity(0.08) : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
                .accessibilityIdentifier("tab-\(tab == .study ? "study" : tab == .history ? "library" : "account")")
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 8)
        .background(Color.white)
        .overlay(alignment: .top) { Divider() }
    }
}

struct AIcademyProfileHubView: View {
    @EnvironmentObject private var session: AIcademyAppSession
    @State private var showingSettings = false
    @State private var showingHelp = false
    @State private var restoreMessage = ""
    @State private var isRestoring = false
    @State private var user = UserService.user

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        AIcademyCarlisleMark(size: 88)

                        VStack(alignment: .leading, spacing: 6) {
                            Text(displayName)
                                .font(.system(size: 26, weight: .black))
                                .foregroundStyle(Color(uiColor: AIcademyTheme.ink))

                            Text(user.email.isEmpty ? "Signed in to AIcademy" : user.email)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color(uiColor: AIcademyTheme.ink).opacity(0.72))

                            AIcademyPlanPill(isPremium: session.isPremium)
                        }

                        Spacer(minLength: 0)
                    }

                    Text("Manage your details, restore a purchase, or get help.")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color(uiColor: AIcademyTheme.ink).opacity(0.72))
                }
                .padding(22)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(Color(uiColor: AIcademyTheme.border), lineWidth: 2)
                )

                VStack(spacing: 12) {
                    Button("Manage Account Details") {
                        showingSettings = true
                    }
                    .buttonStyle(AIcademyFilledButtonStyle())

                    Button(isRestoring ? "Restoring..." : "Restore Purchases") {
                        restorePurchases()
                    }
                    .buttonStyle(AIcademyOutlineButtonStyle())
                    .disabled(isRestoring)

                    Button("Help and Support") {
                        showingHelp = true
                    }
                    .buttonStyle(AIcademyOutlineButtonStyle())

                    Button("Sign Out") {
                        session.signOut()
                    }
                    .buttonStyle(AIcademyOutlineButtonStyle())
                }

                if !restoreMessage.isEmpty {
                    Text(restoreMessage)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(uiColor: AIcademyTheme.ink))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(Color(uiColor: AIcademyTheme.border), lineWidth: 2)
                        )
                }
            }
            .padding(18)
            .padding(.bottom, 24)
        }
        .background(Color.clear)
        .onAppear {
            refreshProfile()
            session.refreshPremium()
        }
        .onReceive(NotificationCenter.default.publisher(for: .studyAIUserDidChange)) { _ in
            refreshProfile()
        }
        .sheet(isPresented: $showingSettings, onDismiss: refreshProfile) {
            AIcademySheetNavigationContainer(identifier: "profileVC", title: "Profile")
        }
        .sheet(isPresented: $showingHelp) {
            AIcademySheetNavigationContainer(identifier: "helpVC", title: "Help")
        }
    }

    private var displayName: String {
        let name = "\(user.firstName) \(user.lastName)".trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Your AIcademy profile" : name
    }

    private func refreshProfile() {
        user = UserService.user
    }

    private func restorePurchases() {
        guard !isRestoring, let userID = Auth.auth().currentUser?.uid else { return }
        restoreMessage = ""
        isRestoring = true
        IAPManager.shared.restore { result in
            isRestoring = false
            guard Auth.auth().currentUser?.uid == userID else { return }
            session.refreshPremium()
            switch result {
            case .success(true): restoreMessage = "Premium has been restored on this account."
            case .success(false): restoreMessage = "No active Premium purchase was found for this account."
            case .failure(let error): restoreMessage = "Restore did not complete. " + error.localizedDescription
            }
        }
    }
}

struct AIcademySheetNavigationContainer: UIViewControllerRepresentable {
    let identifier: String
    let title: String?

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIViewController(context: Context) -> UINavigationController {
        let storyboard = UIStoryboard(name: "Main", bundle: nil)
        let controller = storyboard.instantiateViewController(withIdentifier: identifier)
        if let title, controller.title?.isEmpty != false {
            controller.title = title
        }
        controller.navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close,
            target: context.coordinator,
            action: #selector(Coordinator.closeTapped)
        )
        let navigationController = UINavigationController(rootViewController: controller)
        context.coordinator.navigationController = navigationController
        AIcademyStoryboardNavigationContainer.applyAppearance(to: navigationController)
        return navigationController
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {
    }

    final class Coordinator: NSObject {
        weak var navigationController: UINavigationController?

        @objc func closeTapped() {
            navigationController?.dismiss(animated: true)
        }
    }
}

struct AIcademyStandaloneNavigationContainer: UIViewControllerRepresentable {
    let title: String?
    let makeController: () -> UIViewController

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIViewController(context: Context) -> UINavigationController {
        let controller = makeController()
        if let title, controller.title?.isEmpty != false {
            controller.title = title
        }
        controller.navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close,
            target: context.coordinator,
            action: #selector(Coordinator.closeTapped)
        )
        let navigationController = UINavigationController(rootViewController: controller)
        context.coordinator.navigationController = navigationController
        AIcademyStoryboardNavigationContainer.applyAppearance(to: navigationController)
        return navigationController
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {
    }

    final class Coordinator: NSObject {
        weak var navigationController: UINavigationController?

        @objc func closeTapped() {
            navigationController?.dismiss(animated: true)
        }
    }
}

struct AIcademyStoryboardNavigationContainer: UIViewControllerRepresentable {
    let identifier: String

    func makeUIViewController(context: Context) -> UINavigationController {
        let storyboard = UIStoryboard(name: "Main", bundle: nil)
        let controller = storyboard.instantiateViewController(withIdentifier: identifier)
        let navigationController = UINavigationController(rootViewController: controller)
        Self.applyAppearance(to: navigationController)
        return navigationController
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {
    }

    static func applyAppearance(to navigationController: UINavigationController) {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = AIcademyTheme.surface
        appearance.shadowColor = .clear
        appearance.titleTextAttributes = [.foregroundColor: AIcademyTheme.ink]
        appearance.largeTitleTextAttributes = [.foregroundColor: AIcademyTheme.ink]

        navigationController.navigationBar.standardAppearance = appearance
        navigationController.navigationBar.scrollEdgeAppearance = appearance
        navigationController.navigationBar.compactAppearance = appearance
        navigationController.navigationBar.tintColor = AIcademyTheme.ink
        navigationController.navigationBar.prefersLargeTitles = false
    }
}

struct AIcademySwiftUIBackground: View {
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color(uiColor: AIcademyTheme.softSurface)
            Circle().fill(Color(red: 1, green: 0.88, blue: 0.64).opacity(0.22))
                .frame(width: 220, height: 220).offset(x: 100, y: -70)
            Circle().fill(Color(red: 0.78, green: 0.92, blue: 0.88).opacity(0.2))
                .frame(width: 150, height: 150).offset(x: -250, y: 450)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

private struct StudyBuddyBadge: View {
    let size: CGFloat
    var body: some View {
        Image("Carlisle")
            .resizable().scaledToFit()
            .padding(size * 0.08)
            .frame(width: size, height: size)
            .background(Color(red: 0.93, green: 0.88, blue: 1))
            .clipShape(RoundedRectangle(cornerRadius: size * 0.3))
            .rotationEffect(.degrees(5))
            .overlay(alignment: .topTrailing) {
                Image(systemName: "sparkle")
                    .font(.system(size: size * 0.24, weight: .bold))
                    .foregroundStyle(Color(uiColor: AIcademyTheme.orange))
                    .offset(x: 5, y: -5)
            }
            .accessibilityHidden(true)
    }
}

struct AIcademyCarlisleMark: View {
    let size: CGFloat

    var body: some View {
        Group {
            if let image = UIImage(named: "Carlisle") ?? UIImage(named: "appicon.jpeg") {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "sparkles")
                    .resizable()
                    .scaledToFit()
                    .padding(28)
                    .foregroundStyle(Color(uiColor: AIcademyTheme.ink))
            }
        }
        .frame(width: size, height: size)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(Color(uiColor: AIcademyTheme.border), lineWidth: 2)
        )
        .shadow(color: Color(uiColor: AIcademyTheme.ink).opacity(0.14), radius: 18, y: 12)
    }
}

struct AIcademyFeatureRow: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 18, weight: .heavy))
                .foregroundStyle(Color(uiColor: AIcademyTheme.ink))

            Text(subtitle)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(uiColor: AIcademyTheme.ink).opacity(0.74))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color(uiColor: AIcademyTheme.border), lineWidth: 2)
        )
        .shadow(color: Color(uiColor: AIcademyTheme.ink).opacity(0.08), radius: 14, y: 10)
    }
}

struct AIcademyAuthCard<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 28, weight: .black))
                    .foregroundStyle(Color(uiColor: AIcademyTheme.ink))

                Text(subtitle)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color(uiColor: AIcademyTheme.ink).opacity(0.74))
            }

            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(Color(uiColor: AIcademyTheme.border), lineWidth: 2)
        )
        .shadow(color: Color(uiColor: AIcademyTheme.ink).opacity(0.12), radius: 18, y: 12)
    }
}

struct AIcademyTextField: View {
    let title: String
    @Binding var text: String
    var keyboardType: UIKeyboardType = .default
    var autocapitalization: TextInputAutocapitalization? = .sentences

    var body: some View {
        TextField(title, text: $text)
            .textInputAutocapitalization(autocapitalization)
            .keyboardType(keyboardType)
            .autocorrectionDisabled()
            .padding(.horizontal, 16)
            .frame(height: 54)
            .background(Color(uiColor: AIcademyTheme.softSurface))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color(uiColor: AIcademyTheme.border), lineWidth: 2)
            )
            .foregroundStyle(Color(uiColor: AIcademyTheme.ink))
    }
}

struct AIcademySecureField: View {
    let title: String
    @Binding var text: String

    var body: some View {
        SecureField(title, text: $text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.horizontal, 16)
            .frame(height: 54)
            .background(Color(uiColor: AIcademyTheme.softSurface))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color(uiColor: AIcademyTheme.border), lineWidth: 2)
            )
            .foregroundStyle(Color(uiColor: AIcademyTheme.ink))
    }
}

struct AIcademyRequirementRow: View {
    let text: String
    let isMet: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isMet ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isMet ? Color(uiColor: AIcademyTheme.cyan) : Color(uiColor: AIcademyTheme.ink).opacity(0.4))
            Text(text)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(uiColor: AIcademyTheme.ink).opacity(0.78))
        }
    }
}

struct AIcademyBlockingProgressView: View {
    let title: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.14)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                ProgressView()
                    .tint(Color(uiColor: AIcademyTheme.ink))
                Text(title)
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(Color(uiColor: AIcademyTheme.ink))
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 22)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Color(uiColor: AIcademyTheme.border), lineWidth: 2)
            )
        }
    }
}

struct AIcademySurfaceCard<Content: View>: View {
    var tint: UIColor = AIcademyTheme.border
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(Color(uiColor: tint).opacity(0.55), lineWidth: 2)
            )
            .shadow(color: Color(uiColor: AIcademyTheme.ink).opacity(0.1), radius: 18, y: 10)
    }
}

struct AIcademySelectableCardButtonStyle: ButtonStyle {
    let isSelected: Bool
    let accent: UIColor

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(18)
            .background(isSelected ? Color(uiColor: accent).opacity(configuration.isPressed ? 0.2 : 0.16) : Color.white.opacity(configuration.isPressed ? 0.94 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(
                        Color(uiColor: isSelected ? accent : AIcademyTheme.border),
                        lineWidth: isSelected ? 3 : 2
                    )
            )
            .shadow(color: Color(uiColor: AIcademyTheme.ink).opacity(0.08), radius: 14, y: 8)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}

struct AIcademyFilledButtonStyle: ButtonStyle {
    var fillColor: UIColor = AIcademyTheme.cyan

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded).weight(.bold))
            .foregroundStyle(Color.white)
            .padding(.vertical, 16)
            .padding(.horizontal, 18)
            .background(Color(uiColor: fillColor))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .shadow(color: Color(uiColor: fillColor).opacity(0.20), radius: 0, y: configuration.isPressed ? 1 : 4)
    }
}

struct AIcademyOutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded).weight(.bold))
            .foregroundStyle(Color(uiColor: AIcademyTheme.ink))
            .padding(.vertical, 16)
            .padding(.horizontal, 18)
            .background(Color.white.opacity(configuration.isPressed ? 0.9 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Color(uiColor: AIcademyTheme.border), lineWidth: 2)
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}
