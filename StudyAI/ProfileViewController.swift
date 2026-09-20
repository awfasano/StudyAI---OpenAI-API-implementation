//
//  ProfileViewController.swift
//  StudyAI
//
//  Created by Anthony Fasano on 3/28/23.
//

import UIKit
import FirebaseAuth
import FirebaseFirestore

class ProfileViewController: UIViewController, UITableViewDelegate, UITableViewDataSource, reloadUserDelegate {
    private let profileHeaderTag = 8_701
    private let profilePlanPillTag = 8_702
    private var planSummary = "Plan: Free"
    private var isProfileOperationInProgress = false

    private func buildSettings() -> [String: [String]] {
        ["User Settings":[
            "Change First Name: \(UserService.user.firstName)",
            "Change Last Name: \(UserService.user.lastName)",
            "Update Email Address: \(UserService.user.email)",
            "Verify Email Address",
            "Change Password",
            "Delete Account",
            planSummary,
            "Support: anthony@aicademy.us",
            "Reset AI permission"
        ]]
    }
    
    func reload() {
        settings = buildSettings()
        refreshPlanSummary()
        tableView.reloadData()
    }
    

    lazy var settings = buildSettings()
    let settingsKeys = ["User Settings"]

    
    var userServ:_UserService?

    @IBOutlet weak var email: UITextView!
    @IBOutlet weak var phone: UITextView!
    @IBOutlet weak var tableView: UITableView!
    override func viewDidLoad() {
        super.viewDidLoad()
        AIcademyTheme.applyBackground(to: view)
        view.backgroundColor = .clear
        userServ = UserService
        userServ?.delegate = self
        
        self.navigationController?.navigationBar.topItem?.rightBarButtonItem = UIBarButtonItem(title: "Sign Out", style: .plain, target: self, action: #selector(self.logOutUser))
        
        tableView.delegate = self
        tableView.dataSource = self
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        installProfileHeaderIfNeeded()
        refreshPlanSummary()
        
        // Do any additional setup after loading the view.
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshPlanSummary()
        tableView.reloadData()
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        cell.backgroundColor = .clear
        cell.contentView.backgroundColor = AIcademyTheme.surface
        cell.contentView.layer.cornerRadius = 20
        cell.contentView.layer.borderWidth = 2
        cell.contentView.layer.borderColor = AIcademyTheme.border.cgColor
        cell.contentView.layer.masksToBounds = true
        cell.isUserInteractionEnabled = true
        cell.accessoryType = .none
        cell.accessibilityIdentifier = indexPath.row == 8 ? "account.resetAIPermission" : nil
        
        if indexPath.row == 6 {
            let setting = planSummary
            var config = UIListContentConfiguration.cell()
            config.text = setting
            config.textProperties.color = AIcademyTheme.ink
            config.textProperties.font = .systemFont(ofSize: 16, weight: .bold)
            //config.secondaryText = ""
            cell.contentConfiguration = config
            cell.isUserInteractionEnabled = false
            cell.accessoryType = .none
            return cell
        }
       else if indexPath.row == 3 {
           if Auth.auth().currentUser?.isEmailVerified ?? false {
               let setting = "Email is already Verified"
               var config = UIListContentConfiguration.cell()
               config.text = setting
               config.textProperties.color = AIcademyTheme.ink
               cell.isUserInteractionEnabled = false
               cell.accessoryType = .checkmark

               //config.secondaryText = ""
               cell.contentConfiguration = config
               return cell
           }
           else {

               let setting = "Verify Email Address"
               var config = UIListContentConfiguration.cell()
               config.text = setting
               config.textProperties.color = AIcademyTheme.ink
               //config.secondaryText = ""
               cell.contentConfiguration = config
               return cell
           }
        }
        
        else{
            guard let setting = settings[settingsKeys[indexPath.section]]?[indexPath.row] else{

                return cell
            }
            cell.isUserInteractionEnabled = true
            cell.accessoryType = .none
            var config = UIListContentConfiguration.cell()
            config.text = setting
            config.textProperties.color = AIcademyTheme.ink
            config.textProperties.font = .systemFont(ofSize: 16, weight: .semibold)
            //config.secondaryText = ""
            cell.contentConfiguration = config

        }
        return cell
    }
        
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return settings[settingsKeys[section]]?.count ?? 0
    }
    func numberOfSections(in tableView: UITableView) -> Int {
        return settings.keys.count
    }
    
    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        let keys = Array(settings.keys)
        return keys[section]
    }
    
    func tableView(_ tableView: UITableView, willDisplayHeaderView view: UIView, forSection section: Int) {
        guard let header = view as? UITableViewHeaderFooterView else { return }
        header.textLabel?.font = UIFont.boldSystemFont(ofSize: 16)
        header.textLabel?.frame = header.bounds
        header.textLabel?.textAlignment = .left
        header.textLabel?.textColor = AIcademyTheme.ink
        header.tintColor = .clear
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        60
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        54
    }

    private func installProfileHeaderIfNeeded() {
        guard tableView.tableHeaderView?.tag != profileHeaderTag else { return }

        let header = UIView(frame: CGRect(x: 0, y: 0, width: tableView.bounds.width, height: 196))
        header.tag = profileHeaderTag
        header.backgroundColor = .clear

        let card = UIView(frame: CGRect(x: 20, y: 12, width: header.bounds.width - 40, height: 168))
        AIcademyTheme.styleSurface(card, tint: AIcademyTheme.magenta)
        card.autoresizingMask = [.flexibleWidth]

        let avatar = UIImageView(frame: CGRect(x: 18, y: 18, width: 84, height: 84))
        Utilities.applyHeroImage(avatar)
        card.addSubview(avatar)

        let title = UILabel(frame: CGRect(x: 118, y: 28, width: card.bounds.width - 136, height: 32))
        title.autoresizingMask = [.flexibleWidth]
        title.text = "\(UserService.user.firstName) \(UserService.user.lastName)"
        AIcademyTheme.styleTitle(title, size: 26)
        card.addSubview(title)

        let subtitle = UILabel(frame: CGRect(x: 118, y: 64, width: card.bounds.width - 136, height: 50))
        subtitle.autoresizingMask = [.flexibleWidth]
        subtitle.numberOfLines = 0
        subtitle.text = "Manage your account, verify your email, and keep your study access ready for the next Carlisle session."
        AIcademyTheme.styleSubtitle(subtitle, size: 14)
        card.addSubview(subtitle)

        let pill = UILabel(frame: CGRect(x: 18, y: 120, width: card.bounds.width - 36, height: 30))
        pill.tag = profilePlanPillTag
        pill.autoresizingMask = [.flexibleWidth]
        pill.text = " \(planSummary) "
        pill.font = .systemFont(ofSize: 13, weight: .bold)
        pill.textColor = AIcademyTheme.ink
        pill.backgroundColor = AIcademyTheme.yellow.withAlphaComponent(0.28)
        pill.layer.cornerRadius = 15
        pill.clipsToBounds = true
        pill.textAlignment = .center
        card.addSubview(pill)

        header.addSubview(card)
        tableView.tableHeaderView = header
    }

    private func refreshPlanSummary() {
        guard let userID = Auth.auth().currentUser?.uid else { return }
        IAPManager.shared.getSubscriptionStatus { [weak self] isPremium in
            DispatchQueue.main.async {
                guard let self, Auth.auth().currentUser?.uid == userID else { return }
                self.planSummary = isPremium ? "Plan: Premium Active" : "Plan: Free"
                self.settings = self.buildSettings()
                self.tableView.reloadData()
                if let pill = self.tableView.tableHeaderView?.viewWithTag(self.profilePlanPillTag) as? UILabel {
                    pill.text = " \(self.planSummary) "
                }
            }
        }
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 {
            switch indexPath.row{
            case 0:
                promptForAnswer(fieldUpdating: "First Name", field: "firstName")
          
            case 1:
                promptForAnswer(fieldUpdating: "Last Name", field: "lastName")

            case 2:
               
                promptForAnswerWithPassword(fieldUpdating: "Email", field: "email", type: "email", title: "Update your Email")


            case 3:
                sendVerificationEmail()

            
            case 4:
                sendPasswordReset()

            case 5:
                
                promptForAnswerWithPassword(fieldUpdating: "Password", field: "password", type: "delete", title: "Enter Email and Password to Delete your Account")

            case 8:
                resetAIPermission()
                
            default:
                break
            }
        }
    }

    private func beginProfileOperation(title: String) -> Indicator? {
        guard !isProfileOperationInProgress else { return nil }
        isProfileOperationInProgress = true
        let indicator = Indicator()
        indicator.alert.title = title
        indicator.showIndicator()
        return indicator
    }

    private func resetAIPermission() {
        guard !isProfileOperationInProgress, let userID = Auth.auth().currentUser?.uid else { return }
        let alert = UIAlertController(title: "Reset AI permission?",
            message: "AIcademy will ask before sending any more study content to OpenAI. This does not erase saved study material or content already sent; the privacy policy explains its retention.",
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Reset permission", style: .default) { _ in
            guard Auth.auth().currentUser?.uid == userID else { return }
            StudyAIConsent.shared.erase(userID: userID)
        })
        present(alert, animated: true)
    }

    private func finishProfileOperation(_ indicator: Indicator, userID: String, allowSignedOut: Bool = false, completion: (() -> Void)? = nil) {
        indicator.hideIndicator { [weak self] in
            guard let self else { return }
            self.isProfileOperationInProgress = false
            let currentUserID = Auth.auth().currentUser?.uid
            guard currentUserID == userID || (allowSignedOut && currentUserID == nil) else { return }
            completion?()
        }
    }

    private func sendPasswordReset() {
        guard let user = Auth.auth().currentUser, let address = user.email, !address.isEmpty else {
            displayAlertviewController(title: "Unable to Reset Password", msg: "Sign in with an email account to request a password reset.")
            return
        }
        guard let indicator = beginProfileOperation(title: "Sending reset email...") else { return }
        Auth.auth().sendPasswordReset(withEmail: address) { [weak self] error in
            guard let self else { indicator.hideIndicator(completion: nil); return }
            self.finishProfileOperation(indicator, userID: user.uid) {
                if let error {
                    self.displayAlertviewController(title: "Unable to Send Email", msg: error.localizedDescription)
                } else {
                    self.displayAlertviewController(title: "Password Reset Sent", msg: "Check \(address) for a link to reset your password.")
                }
            }
        }
    }

    private func sendVerificationEmail() {
        guard let user = Auth.auth().currentUser else {
            displayAlertviewController(title: "Sign In Required", msg: "Sign in again to verify your email address.")
            return
        }
        guard let indicator = beginProfileOperation(title: "Checking email verification...") else { return }
        user.reload { [weak self] error in
            guard let self else { indicator.hideIndicator(completion: nil); return }
            guard Auth.auth().currentUser?.uid == user.uid else {
                self.finishProfileOperation(indicator, userID: user.uid)
                return
            }
            if let error {
                self.finishProfileOperation(indicator, userID: user.uid) {
                    self.displayAlertviewController(title: "Unable to Verify Email", msg: error.localizedDescription)
                }
                return
            }
            if user.isEmailVerified {
                self.finishProfileOperation(indicator, userID: user.uid) {
                    self.tableView.reloadData()
                    self.displayAlertviewController(title: "Email Verified", msg: "Your email address is already verified.")
                }
                return
            }
            user.sendEmailVerification { [weak self] error in
                guard let self else { indicator.hideIndicator(completion: nil); return }
                self.finishProfileOperation(indicator, userID: user.uid) {
                    if let error {
                        self.displayAlertviewController(title: "Unable to Send Email", msg: error.localizedDescription)
                    } else {
                        self.displayAlertviewController(title: "Verification Email Sent", msg: "Check your inbox and spam folder for the verification link.")
                    }
                }
            }
        }
    }

    private func deleteAccount(_ user: FirebaseAuth.User, indicator: Indicator) {
        guard Auth.auth().currentUser?.uid == user.uid else {
            finishProfileOperation(indicator, userID: user.uid)
            return
        }
        Task { [weak self] in
            do {
                let outcome = try await AccountDeletionCoordinator.shared.delete(userID: user.uid)
                indicator.hideIndicator {
                    self?.isProfileOperationInProgress = false
                    guard Auth.auth().currentUser == nil || Auth.auth().currentUser?.uid == user.uid else { return }
                    // The SwiftUI session observes the coordinator's completion and
                    // displays its accepted/complete result after leaving Profile.
                    guard !AIcademyRuntime.usesSwiftUIRoot, let self else { return }
                    self.logOutUser()
                    let alert = UIAlertController(title: outcome.status == .complete ? "Account Deleted" : "Deletion Requested", message: outcome.message, preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "OK", style: .default))
                    UIWindow.key?.rootViewController?.present(alert, animated: true)
                }
            } catch {
                guard let self else { indicator.hideIndicator(completion: nil); return }
                self.finishProfileOperation(indicator, userID: user.uid) {
                    self.displayAlertviewController(title: "Unable to Confirm Deletion", msg: error.localizedDescription)
                }
            }
        }
    }

    @objc func logOutUser() {
        guard !isProfileOperationInProgress else { return }
        if AIcademyRuntime.usesSwiftUIRoot {
            AIcademyAppSession.shared.signOut()
            return
        }
        do {
            try Auth.auth().signOut()
        } catch {
            displayAlertviewController(title: "Unable to Sign Out", msg: error.localizedDescription)
            return
        }
        UserService.reset()
        KeychainHelper.shared.save(false, forKey: "premium")
        let controller = UIStoryboard(name: "Main", bundle: nil).instantiateViewController(withIdentifier: "firstVC")
        let window = view.window
        window?.rootViewController = controller
        window?.makeKeyAndVisible()
    }

    func promptForAnswer(fieldUpdating: String, field: String) {
        guard !isProfileOperationInProgress, let user = Auth.auth().currentUser else { return }
        let alert = UIAlertController(title: "Enter New \(fieldUpdating)", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = fieldUpdating }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Submit", style: .default) { [weak self, weak alert] _ in
            guard let self, Auth.auth().currentUser?.uid == user.uid,
                  let answer = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !answer.isEmpty,
                  let indicator = self.beginProfileOperation(title: "Updating your profile...") else { return }
            do {
                try StudyFirestorePrivacy.withDatabase { database in
                    guard Auth.auth().currentUser?.uid == user.uid else { throw StudyAIRequestError.accountChanged }
                    let document = database.collection("users").document(user.uid)
                    database.runTransaction({ transaction, errorPointer -> Any? in
                        guard Auth.auth().currentUser?.uid == user.uid else {
                            errorPointer?.pointee = NSError(domain: "StudyAI.Account", code: 1, userInfo: [NSLocalizedDescriptionKey: "The signed-in account changed. Please try again."])
                            return nil
                        }
                        do {
                            _ = try transaction.getDocument(document)
                            transaction.updateData([field: answer], forDocument: document)
                        } catch {
                            errorPointer?.pointee = error as NSError
                        }
                        return nil
                    }) { [weak self] _, error in
                        guard let self else { indicator.hideIndicator(completion: nil); return }
                        self.finishProfileOperation(indicator, userID: user.uid) {
                            if let error {
                                self.displayAlertviewController(title: "Unable to Update Profile", msg: error.localizedDescription)
                            } else {
                                self.displayAlertviewController(title: "Profile Updated", msg: "Successfully updated your information.")
                            }
                        }
                    }
                }
            } catch {
                self.finishProfileOperation(indicator, userID: user.uid) {
                    self.displayAlertviewController(title: "Unable to Update Profile", msg: error.localizedDescription)
                }
            }
        })
        present(alert, animated: true)
    }

    func promptForAnswerWithPassword(fieldUpdating: String, field: String, type: String, title: String) {
        if type == "password" {
            sendPasswordReset()
            return
        }
        if type == "verify" {
            sendVerificationEmail()
            return
        }

        guard !isProfileOperationInProgress, let user = Auth.auth().currentUser, let currentEmail = user.email else { return }
        let isDeleting = type == "delete"
        let message = isDeleting ? "This permanently deletes your account and study data. This also clears cached cloud data on this device. Sync any other accounts first. Any App Store subscription must be managed separately in your Apple subscription settings." : nil
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addTextField { textField in
            textField.placeholder = isDeleting ? "Your email address" : "New email address"
            textField.keyboardType = .emailAddress
            textField.textContentType = .emailAddress
            textField.autocapitalizationType = .none
            textField.autocorrectionType = .no
        }
        alert.addTextField { textField in
            textField.placeholder = "Current password"
            textField.textContentType = .password
            textField.isSecureTextEntry = true
        }
        if isDeleting {
            alert.addAction(UIAlertAction(title: "Manage Apple Subscription", style: .default) { _ in
                guard let url = URL(string: "https://apps.apple.com/account/subscriptions") else { return }
                UIApplication.shared.open(url)
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: isDeleting ? "Delete Account" : "Update Email", style: isDeleting ? .destructive : .default) { [weak self, weak alert] _ in
            guard let self, let alert, Auth.auth().currentUser?.uid == user.uid else { return }
            let address = alert.textFields?[0].text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            // Spaces can be part of an existing password; do not trim them.
            let password = alert.textFields?[1].text ?? ""
            guard !address.isEmpty, !password.isEmpty else {
                DispatchQueue.main.async {
                    self.displayAlertviewController(title: "Missing Information", msg: "Enter your email address and current password.")
                }
                return
            }
            guard !isDeleting || address.caseInsensitiveCompare(currentEmail) == .orderedSame else {
                DispatchQueue.main.async {
                    self.displayAlertviewController(title: "Email Does Not Match", msg: "Enter the email address for the account you are signed in to.")
                }
                return
            }

            guard let indicator = self.beginProfileOperation(title: "Confirming your account...") else { return }
            let credential = EmailAuthProvider.credential(withEmail: currentEmail, password: password)
            user.reauthenticate(with: credential) { [weak self] _, error in
                guard let self else { indicator.hideIndicator(completion: nil); return }
                guard Auth.auth().currentUser?.uid == user.uid else {
                    self.finishProfileOperation(indicator, userID: user.uid)
                    return
                }
                if let error {
                    self.finishProfileOperation(indicator, userID: user.uid) {
                        self.displayAlertviewController(title: "Unable to Confirm Account", msg: error.localizedDescription)
                    }
                    return
                }
                if isDeleting {
                    self.deleteAccount(user, indicator: indicator)
                    return
                }
                // Firebase changes the sign-in address only after the new inbox
                // verifies ownership. Keep the current profile email until then.
                user.sendEmailVerification(beforeUpdatingEmail: address) { [weak self] error in
                    guard let self else { indicator.hideIndicator(completion: nil); return }
                    self.finishProfileOperation(indicator, userID: user.uid) {
                        if let error {
                            self.displayAlertviewController(title: "Unable to Verify New Email", msg: error.localizedDescription)
                        } else {
                            self.displayAlertviewController(title: "Check Your New Email", msg: "We sent a verification link to \(address). Open that link to confirm the change. Your current email stays in use until verification is complete.")
                        }
                    }
                }
            }
        })
        present(alert, animated: true)
    }

    func displayAlertviewController(title:String,msg:String){
        let alert = UIAlertController(title:title, message: msg, preferredStyle: UIAlertController.Style.alert)
        alert.addAction(UIAlertAction(title: "ok", style: .default, handler: { UIAlertAction in
        }))
        self.present(alert, animated: true, completion: nil)
    }
    
    
    
    /*
    // MARK: - Navigation

    // In a storyboard-based application, you will often want to do a little preparation before navigation
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        // Get the new view controller using segue.destination.
        // Pass the selected object to the new view controller.
    }
    */

}

import Combine
import FirebaseFunctions

extension Notification.Name {
    static let studyAIAccountDeletionSubmitted = Notification.Name("StudyAIAccountDeletionSubmitted")
    static let studyAIAccountDeletionAccepted = Notification.Name("StudyAIAccountDeletionAccepted")
    static let studyAIAccountDeletionRejected = Notification.Name("StudyAIAccountDeletionRejected")
    static let studyAIAccountDeletionFinished = Notification.Name("StudyAIAccountDeletionFinished")
}

struct AccountDeletionReply: Equatable {
    enum Status: String, Codable { case complete, pending }
    let status: Status
    let requestID: String

    init(status: Status, requestID: String) {
        self.status = status
        self.requestID = requestID
    }

    init(data: Any) throws {
        guard let dictionary = data as? [String: Any],
              let statusValue = dictionary["status"] as? String,
              let status = Status(rawValue: statusValue),
              let requestID = dictionary["requestID"] as? String,
              !requestID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              requestID.utf8.count <= 256 else { throw AccountDeletionError.invalidResponse }
        self.init(status: status, requestID: requestID)
    }
}

struct AccountDeletionOutcome: Equatable {
    let userID: String
    let status: AccountDeletionReply.Status
    let requestID: String
    let localCleanupError: String?
    let serverConfirmed: Bool

    init(userID: String, status: AccountDeletionReply.Status, requestID: String, localCleanupError: String?, serverConfirmed: Bool = true) {
        self.userID = userID
        self.status = status
        self.requestID = requestID
        self.localCleanupError = localCleanupError
        self.serverConfirmed = serverConfirmed
    }

    var message: String {
        let remoteMessage: String
        if !serverConfirmed {
            remoteMessage = "We could not confirm server deletion. Your request may still be processing. Sign in again to retry and confirm deletion."
        } else if status == .complete {
            remoteMessage = "Your account and its server data have been deleted."
        } else {
            remoteMessage = "Your deletion request has been accepted. Server cleanup is queued and can take several minutes."
        }
        let subscriptionMessage = " Deleting an account does not cancel an App Store subscription. Manage any subscription in your Apple subscription settings."
        if let localCleanupError {
            return remoteMessage + " Some local cleanup needs another attempt: " + localCleanupError + subscriptionMessage
        }
        return remoteMessage + " Local study data has been removed from this device." + subscriptionMessage
    }
}

enum AccountDeletionError: LocalizedError {
    case accountChanged, alreadyRunning, invalidResponse, timedOut
    var errorDescription: String? {
        switch self {
        case .accountChanged: return "The signed-in account changed. Sign in again before deleting an account."
        case .alreadyRunning: return "An account deletion request is already running."
        case .invalidResponse: return "The server did not confirm your deletion request. Please try again."
        case .timedOut: return "We couldn't confirm deletion before the request timed out. Please check your connection and try again."
        }
    }
}

/// The accepted marker survives interrupted cleanup and prevents a pending
/// deletion from opening a normal signed-in session on a later launch.
@MainActor
final class AccountDeletionCoordinator: ObservableObject {
    typealias Transport = (String, TimeInterval) async throws -> AccountDeletionReply
    typealias LocalWipe = (String) throws -> Void
    typealias CacheWipe = (String) async throws -> Void

    static let shared = AccountDeletionCoordinator(
        transport: firebaseTransport,
        localWipe: eraseAccountFiles,
        cacheWipe: { try await StudyFirestorePrivacy.shared.purgeForDeletion(userID: $0) },
        currentUserID: { Auth.auth().currentUser?.uid },
        currentUserEmail: { Auth.auth().currentUser?.email },
        signOut: { userID in
            guard Auth.auth().currentUser?.uid == userID || Auth.auth().currentUser == nil else { return }
            try Auth.auth().signOut()
            UserService.reset()
            KeychainHelper.shared.save(false, forKey: "premium")
        }
    )

    @Published private(set) var activeUserID: String?
    @Published private(set) var lastOutcome: AccountDeletionOutcome?
    private let transport: Transport
    private let localWipe: LocalWipe
    private let cacheWipe: CacheWipe
    private let currentUserID: () -> String?
    private let currentUserEmail: () -> String?
    private let signOut: (String) throws -> Void
    private let defaults: UserDefaults
    private let notifications: NotificationCenter
    private let now: () -> TimeInterval
    private let sleep: (TimeInterval) async throws -> Void
    private let maximumDuration: TimeInterval
    private let maximumAttempts: Int
    private static let markerPrefix = "studyai.accountDeletion.accepted."
    private static let submissionPrefix = "studyai.accountDeletion.submitted."

    private struct AcceptedRequest: Codable {
        let requestID: String
        var status: AccountDeletionReply.Status
    }

    init(
        transport: @escaping Transport,
        localWipe: @escaping LocalWipe,
        cacheWipe: @escaping CacheWipe = { _ in },
        currentUserID: @escaping () -> String?,
        currentUserEmail: @escaping () -> String? = { nil },
        signOut: @escaping (String) throws -> Void,
        defaults: UserDefaults = .standard,
        notifications: NotificationCenter = .default,
        now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        sleep: @escaping (TimeInterval) async throws -> Void = { interval in
            try await Task.sleep(nanoseconds: UInt64(max(0, interval) * 1_000_000_000))
        },
        maximumDuration: TimeInterval = 15,
        maximumAttempts: Int = 4
    ) {
        self.transport = transport
        self.localWipe = localWipe
        self.cacheWipe = cacheWipe
        self.currentUserID = currentUserID
        self.currentUserEmail = currentUserEmail
        self.signOut = signOut
        self.defaults = defaults
        self.notifications = notifications
        self.now = now
        self.sleep = sleep
        self.maximumDuration = max(0.1, min(maximumDuration, 15))
        self.maximumAttempts = max(1, min(maximumAttempts, 4))
    }

    func isRunning(userID: String) -> Bool { activeUserID == userID }

    func isDeletionPending(userID: String) -> Bool {
        // A malformed marker also blocks access; it must never reopen an account
        // merely because local deletion metadata could not be decoded.
        defaults.object(forKey: Self.markerPrefix + userID) != nil
            || defaults.object(forKey: Self.submissionPrefix + userID) != nil
    }

    func isDeletionServerConfirmed(userID: String) -> Bool {
        acceptedRequest(userID: userID) != nil
    }

    func resumeAllPendingLocalCleanup() throws {
        let prefixes = [Self.markerPrefix, Self.submissionPrefix]
        let userIDs = Set(defaults.dictionaryRepresentation().keys.compactMap { key -> String? in
            guard let prefix = prefixes.first(where: { key.hasPrefix($0) }) else { return nil }
            let userID = String(key.dropFirst(prefix.count))
            return userID.isEmpty ? nil : userID
        })
        var failures: [String] = []
        for userID in userIDs.sorted() {
            do { try erasePendingLocalData(userID: userID) }
            catch { failures.append(error.localizedDescription) }
        }
        // Keep every marker, including successfully erased accounts: unconfirmed
        // server requests still need confirmation, and accepted accounts stay closed.
        if !failures.isEmpty {
            throw NSError(domain: "StudyAI.AccountDeletion", code: 3, userInfo: [NSLocalizedDescriptionKey: failures.joined(separator: " ")])
        }
    }

    func erasePendingLocalData(userID: String) throws {
        guard isDeletionPending(userID: userID) else { return }
        defaults.removeObject(forKey: "studyai.registration.pending." + userID)
        if let data = defaults.data(forKey: "studyai.registration.draft"),
           let draft = try? JSONDecoder().decode(AIcademyAppSession.PendingRegistration.self, from: data),
           draft.userID == userID || (currentUserID() == userID && draft.email.caseInsensitiveCompare(currentUserEmail() ?? "") == .orderedSame) {
            defaults.removeObject(forKey: "studyai.registration.draft")
        }
        try localWipe(userID)
    }

    func delete(userID: String) async throws -> AccountDeletionOutcome {
        guard activeUserID == nil else { throw AccountDeletionError.alreadyRunning }
        guard !userID.isEmpty, currentUserID() == userID else { throw AccountDeletionError.accountChanged }
        activeUserID = userID
        lastOutcome = nil
        defer { if activeUserID == userID { activeUserID = nil } }
        let deadline = now() + maximumDuration
        var accepted = acceptedRequest(userID: userID)
        let hadUnconfirmedSubmission = defaults.object(forKey: Self.submissionPrefix + userID) != nil
        let submissionID = defaults.string(forKey: Self.submissionPrefix + userID) ?? "unconfirmed-" + UUID().uuidString
        if accepted == nil {
            defaults.set(submissionID, forKey: Self.submissionPrefix + userID)
            notifications.post(name: .studyAIAccountDeletionSubmitted, object: self, userInfo: ["userID": userID])
        }
        var cleanupError: String?

        for attempt in 0..<maximumAttempts {
            guard currentUserID() == userID else {
                if accepted != nil || hadUnconfirmedSubmission { break }
                defaults.removeObject(forKey: Self.submissionPrefix + userID)
                notifications.post(name: .studyAIAccountDeletionRejected, object: self, userInfo: ["userID": userID, "message": AccountDeletionError.accountChanged.localizedDescription])
                throw AccountDeletionError.accountChanged
            }
            let remaining = deadline - now()
            guard remaining > 0 else { break }
            do {
                let reply = try await transport(userID, min(remaining, 8))
                if let existing = accepted, existing.requestID != reply.requestID {
                    throw AccountDeletionError.invalidResponse
                }
                let isFirstAcceptance = accepted == nil
                accepted = AcceptedRequest(requestID: reply.requestID, status: reply.status)
                // Persistence precedes notification and filesystem mutation so a
                // crash cannot leave the accepted account usable on relaunch.
                accepted = try save(accepted!, userID: userID)
                if isFirstAcceptance {
                    notifications.post(name: .studyAIAccountDeletionAccepted, object: self, userInfo: ["userID": userID])
                    do { try erasePendingLocalData(userID: userID) }
                    catch { cleanupError = error.localizedDescription }
                }
                if accepted?.status == .complete { break }
            } catch {
                // Once accepted, transport failure cannot undo deletion or reopen
                // access. The backend worker continues and the result stays pending.
                accepted = accepted ?? acceptedRequest(userID: userID)
                if accepted == nil, !hadUnconfirmedSubmission, Self.isDefinitiveRejection(error) {
                    defaults.removeObject(forKey: Self.submissionPrefix + userID)
                    notifications.post(name: .studyAIAccountDeletionRejected, object: self, userInfo: ["userID": userID, "message": error.localizedDescription])
                    throw error
                }
                break
            }
            guard attempt + 1 < maximumAttempts, deadline - now() > 1, currentUserID() == userID else { break }
            do { try await sleep(min(1, deadline - now())) }
            catch { break }
        }
        // An unknown transport outcome keeps its submission marker. The user
        // requested deletion, so local cleanup is authorized even without a reply.
        // Never label this as server acceptance or completion.
        // Retry every independent local store even if an earlier attempt failed.
        do {
            try erasePendingLocalData(userID: userID)
            cleanupError = nil
        } catch {
            cleanupError = error.localizedDescription
        }
        if currentUserID() == userID || currentUserID() == nil {
            do { try await cacheWipe(userID) }
            catch { cleanupError = [cleanupError, error.localizedDescription].compactMap { $0 }.joined(separator: " ") }
        }
        // Cache cleanup can suspend while another account signs in.
        if currentUserID() == userID || currentUserID() == nil {
            do { try signOut(userID) }
            catch { cleanupError = [cleanupError, error.localizedDescription].compactMap { $0 }.joined(separator: " ") }
        }
        let outcome = AccountDeletionOutcome(userID: userID, status: accepted?.status ?? .pending, requestID: accepted?.requestID ?? submissionID, localCleanupError: cleanupError, serverConfirmed: accepted != nil)
        activeUserID = nil
        lastOutcome = outcome
        notifications.post(name: .studyAIAccountDeletionFinished, object: self, userInfo: [
            "userID": userID, "status": outcome.status.rawValue,
            "requestID": outcome.requestID, "message": outcome.message, "serverConfirmed": outcome.serverConfirmed
        ])
        return outcome
    }

    func reconcileAcceptedResponse(_ reply: AccountDeletionReply, userID: String) async {
        if let existing = acceptedRequest(userID: userID), existing.requestID != reply.requestID { return }
        let isFirstAcceptance = acceptedRequest(userID: userID) == nil
        let saved: AcceptedRequest
        do { saved = try save(AcceptedRequest(requestID: reply.requestID, status: reply.status), userID: userID) }
        catch { return }
        if isFirstAcceptance {
            notifications.post(name: .studyAIAccountDeletionAccepted, object: self, userInfo: ["userID": userID])
        }
        var cleanupError: String?
        do { try erasePendingLocalData(userID: userID) }
        catch { cleanupError = error.localizedDescription }
        if currentUserID() == userID || currentUserID() == nil {
            do { try await cacheWipe(userID) }
            catch { cleanupError = [cleanupError, error.localizedDescription].compactMap { $0 }.joined(separator: " ") }
        }
        // Cache cleanup can suspend while another account signs in.
        if currentUserID() == userID || currentUserID() == nil {
            do { try signOut(userID) }
            catch { cleanupError = [cleanupError, error.localizedDescription].compactMap { $0 }.joined(separator: " ") }
        }
        let outcome = AccountDeletionOutcome(userID: userID, status: saved.status, requestID: saved.requestID, localCleanupError: cleanupError)
        lastOutcome = outcome
        notifications.post(name: .studyAIAccountDeletionFinished, object: self, userInfo: [
            "userID": userID, "status": outcome.status.rawValue,
            "requestID": outcome.requestID, "message": outcome.message, "serverConfirmed": outcome.serverConfirmed
        ])
    }

    private func acceptedRequest(userID: String) -> AcceptedRequest? {
        guard let data = defaults.data(forKey: Self.markerPrefix + userID) else { return nil }
        return try? JSONDecoder().decode(AcceptedRequest.self, from: data)
    }

    private func save(_ request: AcceptedRequest, userID: String) throws -> AcceptedRequest {
        let existing = acceptedRequest(userID: userID)
        let saved = existing?.requestID == request.requestID && existing?.status == .complete ? existing! : request
        defaults.set(try JSONEncoder().encode(saved), forKey: Self.markerPrefix + userID)
        defaults.removeObject(forKey: Self.submissionPrefix + userID)
        return saved
    }

    static func isDefinitiveRejection(_ error: Error) -> Bool {
        if let local = error as? AccountDeletionError {
            if case .accountChanged = local { return true }
            if case .alreadyRunning = local { return true }
        }
        let error = error as NSError
        guard error.domain == FunctionsErrorDomain else { return false }
        return [FunctionsErrorCode.unauthenticated, .permissionDenied, .invalidArgument, .failedPrecondition]
            .contains { $0.rawValue == error.code }
    }

    private static func firebaseTransport(userID: String, timeout: TimeInterval) async throws -> AccountDeletionReply {
        guard Auth.auth().currentUser?.uid == userID else { throw AccountDeletionError.accountChanged }
        return try await withCheckedThrowingContinuation { continuation in
            var finished = false
            let finish: (Result<AccountDeletionReply, Error>) -> Void = { result in
                guard !finished else { return }
                finished = true
                continuation.resume(with: result)
            }
            let callable = Functions.functions().httpsCallable("deleteStudyAccount")
            callable.timeoutInterval = timeout
            callable.call(["expectedUserID": userID]) { result, error in
                Task { @MainActor in
                    if let error { finish(.failure(error)) }
                    else if let data = result?.data {
                        do {
                            let reply = try AccountDeletionReply(data: data)
                            if finished {
                                // Timing out the UI must not discard a later
                                // server acceptance or leave this UID's files behind.
                                await AccountDeletionCoordinator.shared.reconcileAcceptedResponse(reply, userID: userID)
                            } else { finish(.success(reply)) }
                        } catch { finish(.failure(error)) }
                    } else { finish(.failure(AccountDeletionError.invalidResponse)) }
                }
            }
            // Also bound token/context preparation, which can precede the SDK's
            // HTTP timeout. A late callback cannot resume the continuation twice.
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
                finish(.failure(AccountDeletionError.timedOut))
            }
        }
    }

    private static func eraseAccountFiles(userID: String) throws {
        var failures: [String] = []
        let erasers: [LocalWipe] = [
            { try StudyProgressStore.shared.eraseLocalAccountData(userID: $0) },
            { try FreeResponseDiskHistory().erase(userID: $0) },
            { try SourceEvidenceVault.shared.erase(userID: $0) },
            { try StudyAIRequestRegistry.shared.erase(userID: $0) },
            { StudyAIConsent.shared.erase(userID: $0) }
        ]
        for erase in erasers {
            do { try erase(userID) }
            catch { failures.append(error.localizedDescription) }
        }
        if !failures.isEmpty {
            throw NSError(domain: "StudyAI.AccountDeletion", code: 2, userInfo: [NSLocalizedDescriptionKey: failures.joined(separator: " ")])
        }
    }
}
