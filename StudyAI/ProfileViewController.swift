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
            "Support: anthony@aicademy.us"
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
        // Release follow-up: Auth deletion does not remove Firestore profile or
        // study history. Remote data cleanup needs a verified backend workflow.
        user.delete { [weak self] error in
            guard let self else { indicator.hideIndicator(completion: nil); return }
            self.finishProfileOperation(indicator, userID: user.uid, allowSignedOut: error == nil) {
                if let error {
                    self.displayAlertviewController(title: "Unable to Delete Account", msg: error.localizedDescription)
                    return
                }
                self.logOutUser()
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
            let database = Firestore.firestore()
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
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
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
                user.updateEmail(to: address) { [weak self] error in
                    guard let self else { indicator.hideIndicator(completion: nil); return }
                    guard Auth.auth().currentUser?.uid == user.uid else {
                        self.finishProfileOperation(indicator, userID: user.uid)
                        return
                    }
                    if let error {
                        self.finishProfileOperation(indicator, userID: user.uid) {
                            self.displayAlertviewController(title: "Unable to Update Email", msg: error.localizedDescription)
                        }
                        return
                    }
                    let database = Firestore.firestore()
                    let document = database.collection("users").document(user.uid)
                    database.runTransaction({ transaction, errorPointer -> Any? in
                        guard Auth.auth().currentUser?.uid == user.uid else {
                            errorPointer?.pointee = NSError(domain: "StudyAI.Account", code: 1, userInfo: [NSLocalizedDescriptionKey: "The signed-in account changed. Please try again."])
                            return nil
                        }
                        do {
                            _ = try transaction.getDocument(document)
                            transaction.updateData([field: address, "isVerifiable": false], forDocument: document)
                        } catch {
                            errorPointer?.pointee = error as NSError
                        }
                        return nil
                    }) { [weak self] _, error in
                        guard let self else { indicator.hideIndicator(completion: nil); return }
                        self.finishProfileOperation(indicator, userID: user.uid) {
                            if let error {
                                self.displayAlertviewController(title: "Profile Update Failed", msg: "Your sign-in email changed, but your profile could not be updated. " + error.localizedDescription)
                            } else {
                                self.displayAlertviewController(title: "Email Updated", msg: "Your email address was successfully updated.")
                            }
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
