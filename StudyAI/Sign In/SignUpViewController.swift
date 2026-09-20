//
//  SignUpViewController.swift
//  Waited
//
//  Created by Anthony Fasano on 12/14/20.
//

import UIKit
import FirebaseAuth
import Firebase
import FirebaseFirestore

class SignUpViewController: UIViewController,UITextFieldDelegate {
    @IBOutlet weak var firstNameTextField: UITextField!
    @IBOutlet weak var lastNameTextField: UITextField!
    @IBOutlet weak var emailTextField: UITextField!
    @IBOutlet weak var passwordTextField: UITextField!
    @IBOutlet weak var confirmPasswordTextField: UITextField!
    @IBOutlet weak var signUpButton: UIButton!
    @IBOutlet weak var activityIndicator: UIActivityIndicatorView!
    @IBOutlet weak var errorLabel: UILabel!
    @IBOutlet weak var eightCharacters: UILabel!
    @IBOutlet weak var numberPass: UILabel!
    @IBOutlet weak var phoneNumberTextField: UITextField!
    @IBOutlet weak var specialCharacter: UILabel!
    private let formCard = UIView()
    private let titleLabel = UILabel()
    private var isCreatingAccount = false
    private var pendingProfileUserID: String?
    
    
    override func viewDidLoad() {
        super.viewDidLoad()
        AIcademyTheme.applyBackground(to: view)
        firstNameTextField.delegate = self
        lastNameTextField.delegate = self
        emailTextField.delegate = self
        passwordTextField.delegate = self
        confirmPasswordTextField.delegate = self
        
        eightCharacters.isHidden = true
        numberPass.isHidden = true
        specialCharacter.isHidden = true
        
        errorLabel.alpha = 0
        
        confirmPasswordTextField.addTarget(self, action: #selector(textFieldDidChange(_:)), for: .editingChanged)
        passwordTextField.addTarget(self, action: #selector(textFieldDidChange(_:)), for: .editingChanged)

        
        Utilities.styleFillButton(signUpButton)
        Utilities.styleTextField(firstNameTextField, color: nil)
        Utilities.styleTextField(lastNameTextField, color: nil)
        Utilities.styleTextField(emailTextField, color: nil)
        Utilities.styleTextField(passwordTextField, color: nil)
        Utilities.styleTextField(confirmPasswordTextField, color: nil)
        Utilities.styleTextField(phoneNumberTextField, color: nil)
        configureChrome()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let top = max(view.safeAreaInsets.top + 18, firstNameTextField.frame.minY - 82)
        let height = signUpButton.frame.maxY - top + 36
        formCard.frame = CGRect(x: 14, y: top, width: view.bounds.width - 28, height: height)
        titleLabel.frame = CGRect(x: formCard.frame.minX + 24, y: formCard.frame.minY + 18, width: formCard.frame.width - 48, height: 36)
        view.sendSubviewToBack(formCard)
    }

    private func configureChrome() {
        AIcademyTheme.styleSurface(formCard)
        view.insertSubview(formCard, at: 1)
        AIcademyTheme.styleTitle(titleLabel, size: 28)
        titleLabel.text = "Create your AIcademy account"
        titleLabel.adjustsFontSizeToFitWidth = true
        view.addSubview(titleLabel)
        errorLabel.textColor = AIcademyTheme.magenta
    }
    
    func validateFields() -> String? {
        let namesAndEmail = [firstNameTextField.text, lastNameTextField.text, emailTextField.text]
        let password = passwordTextField.text ?? ""
        let confirmation = confirmPasswordTextField.text ?? ""
        guard namesAndEmail.allSatisfy({ !($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              !password.isEmpty, !confirmation.isEmpty else {
            return "Please fill in all fields."
        }
        guard Utilities.isPasswordValid(password) else {
            return "Please use at least 8 characters, a number, and a special character."
        }
        return password == confirmation ? nil : "Passwords do not match."
    }

    private func setCreatingAccount(_ value: Bool) {
        isCreatingAccount = value
        signUpButton.isEnabled = !value
        navigationItem.hidesBackButton = value
    }

    @IBAction func signUpOnTapped(_ sender: Any) {
        guard !isCreatingAccount else { return }
        let firstName = (firstNameTextField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let lastName = (lastNameTextField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let pendingUserID = pendingProfileUserID {
            guard let user = Auth.auth().currentUser, user.uid == pendingUserID else {
                showError("The signed-in account changed. Return to sign in before continuing.")
                return
            }
            guard !firstName.isEmpty, !lastName.isEmpty else {
                showError("Please enter your first and last name.")
                return
            }
            setCreatingAccount(true)
            errorLabel.alpha = 0
            let indicator = Indicator()
            indicator.alert.title = "Saving your profile..."
            indicator.showIndicator()
            saveProfile(for: user, firstName: firstName, lastName: lastName, indicator: indicator)
            return
        }
        if let error = validateFields() {
            showError(error)
            return
        }
        let email = (emailTextField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let password = passwordTextField.text ?? ""
        setCreatingAccount(true)
        errorLabel.alpha = 0
        let indicator = Indicator()
        indicator.showIndicator()
        let usesSession = AIcademyRuntime.usesSwiftUIRoot
        if usesSession {
            AIcademyAppSession.shared.beginRegistration(firstName: firstName, lastName: lastName, email: email)
        }
        Auth.auth().createUser(withEmail: email, password: password) { [weak self] result, error in
            guard let user = result?.user, error == nil else {
                indicator.hideIndicator {
                    if usesSession { AIcademyAppSession.shared.registrationFailed() }
                    self?.setCreatingAccount(false)
                    self?.showError(error?.localizedDescription ?? "Unable to create your account. Please try again.")
                }
                return
            }
            guard Auth.auth().currentUser?.uid == user.uid else {
                indicator.hideIndicator {
                    if usesSession { AIcademyAppSession.shared.registrationFailed() }
                    self?.setCreatingAccount(false)
                }
                return
            }
            if usesSession {
                indicator.hideIndicator {
                    self?.setCreatingAccount(false)
                    self?.passwordTextField.text = ""
                    self?.confirmPasswordTextField.text = ""
                    AIcademyAppSession.shared.finishAccountCreation(for: user, firstName: firstName, lastName: lastName, email: email)
                }
                return
            }
            guard let self else {
                indicator.hideIndicator(completion: nil)
                return
            }
            self.pendingProfileUserID = user.uid
            self.emailTextField.isEnabled = false
            self.passwordTextField.text = ""
            self.confirmPasswordTextField.text = ""
            self.passwordTextField.isEnabled = false
            self.confirmPasswordTextField.isEnabled = false
            self.signUpButton.setTitle("Retry saving profile", for: .normal)
            self.saveProfile(for: user, firstName: firstName, lastName: lastName, indicator: indicator)
        }
    }

    private func saveProfile(for user: FirebaseAuth.User, firstName: String, lastName: String, indicator: Indicator) {
        guard Auth.auth().currentUser?.uid == user.uid else {
            indicator.hideIndicator { [weak self] in self?.setCreatingAccount(false) }
            return
        }
        do {
            try StudyFirestorePrivacy.withDatabase { database in
                guard Auth.auth().currentUser?.uid == user.uid else { throw StudyAIRequestError.accountChanged }
                let document = database.collection("users").document(user.uid)
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyy-MM-dd"
                let usageDate = formatter.string(from: Date())
                // Transactions fail offline instead of queuing an unbounded profile write.
                // A retry must preserve any existing subscription and usage information.
                database.runTransaction({ transaction, errorPointer -> Any? in
                    guard Auth.auth().currentUser?.uid == user.uid else {
                        errorPointer?.pointee = NSError(domain: "StudyAI.Account", code: 1, userInfo: [NSLocalizedDescriptionKey: "The signed-in account changed. Please try again."])
                        return nil
                    }
                    do {
                        let snapshot = try transaction.getDocument(document)
                        let data = AIcademyAppSession.registrationProfileData(
                            firstName: firstName, lastName: lastName, email: user.email ?? "",
                            userID: user.uid, profileExists: snapshot.exists, dailyUsageDate: usageDate
                        )
                        transaction.setData(data, forDocument: document, merge: true)
                    } catch {
                        errorPointer?.pointee = error as NSError
                    }
                    return nil
                }) { [weak self] _, error in
                    indicator.hideIndicator {
                        guard let self else { return }
                        self.setCreatingAccount(false)
                        guard Auth.auth().currentUser?.uid == user.uid else { return }
                        if let error {
                            self.showError("Your account is created, but your profile couldn't be saved. Retry saving your profile. " + error.localizedDescription)
                            return
                        }
                        self.pendingProfileUserID = nil
                        user.sendEmailVerification(completion: nil)
                        UserService.getCurrentUser()
                        self.transitionToHome()
                    }
                }
            }
        } catch {
            indicator.hideIndicator { [weak self] in
                guard let self else { return }
                self.setCreatingAccount(false)
                guard Auth.auth().currentUser?.uid == user.uid else { return }
                self.showError("Your account is created, but your profile couldn't be saved. Retry saving your profile. " + error.localizedDescription)
            }
        }
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
      if textField == firstNameTextField {
        firstNameTextField.resignFirstResponder()
        lastNameTextField.becomeFirstResponder()
      }
      else if textField == lastNameTextField {
        lastNameTextField.resignFirstResponder()
        emailTextField.becomeFirstResponder()
      }
      else if textField == emailTextField {
        emailTextField.resignFirstResponder()
        passwordTextField.becomeFirstResponder()
      }
      else if textField == passwordTextField {
        passwordTextField.resignFirstResponder()
        confirmPasswordTextField.becomeFirstResponder()
      }
      else if textField == confirmPasswordTextField {
        confirmPasswordTextField.resignFirstResponder()
      }
        return true
    }
    
    
    func textFieldDidEndEditing(_ textField: UITextField) {
        let password = (passwordTextField.text ?? "")
        let confirmPassword = (confirmPasswordTextField.text ?? "")

        if textField == confirmPasswordTextField ||  textField == passwordTextField{
            eightCharacters.isHidden = true
            numberPass.isHidden = true
            specialCharacter.isHidden = true
        }
        
        if textField == confirmPasswordTextField ||  textField == passwordTextField{
            if Utilities.isPasswordValid(password) {
                Utilities.styleTextField(passwordTextField, color: UIColor(red: 0, green: 1, blue: 0, alpha: 1))

                if password.elementsEqual(confirmPassword ) {
                        Utilities.styleTextField(confirmPasswordTextField, color: UIColor(red: 0, green: 1, blue: 0, alpha: 1))
                        
                }
                else {
                    Utilities.styleTextField(confirmPasswordTextField, color: UIColor(red: 1, green: 0, blue: 0, alpha: 1))

                }
            }
            else {
                Utilities.styleTextField(confirmPasswordTextField, color: UIColor(red: 1, green: 0, blue: 0, alpha: 1))
                Utilities.styleTextField(passwordTextField, color: UIColor(red: 1, green: 0, blue: 0, alpha: 1))

            }
        }
      }
    
    @objc private func textFieldDidChange(_ textField: UITextField) {
        let password = (passwordTextField.text ?? "")
        let confirmPassword = (confirmPasswordTextField.text ?? "")

        if textField == confirmPasswordTextField ||  textField == passwordTextField{
            if Utilities.isPasswordValid(password) {
                Utilities.styleTextField(passwordTextField, color: UIColor(red: 0, green: 1, blue: 0, alpha: 1))

                if password.elementsEqual(confirmPassword) {
                        Utilities.styleTextField(confirmPasswordTextField, color: UIColor(red: 0, green: 1, blue: 0, alpha: 1))
                        
                }
                else {
                    Utilities.styleTextField(confirmPasswordTextField, color: UIColor(red: 1, green: 0, blue: 0, alpha: 1))

                }
            }
            let decimalCharacters = CharacterSet.decimalDigits
            let decimalRange = password.rangeOfCharacter(from: decimalCharacters)
            let specialCharactersCheck = CharacterSet(charactersIn: "$@$#!%*?&")
            
            let specialRange = password.rangeOfCharacter(from: specialCharactersCheck)
            specialCharacter.textColor = .systemRed
            eightCharacters.textColor = .systemRed
            numberPass.textColor = .systemRed

            
            if (specialRange != nil){
                specialCharacter.textColor = .systemGreen
            }
            if password.count > 7 {
                eightCharacters.textColor = .systemGreen
            }
            if (decimalRange != nil) {
                numberPass.textColor = .systemGreen
            }
            
            else {
                Utilities.styleTextField(confirmPasswordTextField, color: UIColor(red: 1, green: 0, blue: 0, alpha: 1))
                Utilities.styleTextField(passwordTextField, color: UIColor(red: 1, green: 0, blue: 0, alpha: 1))

            }
        }
    }
    
    func textFieldDidBeginEditing(_ textField: UITextField) {
        if textField == passwordTextField{
            eightCharacters.isHidden = false
            numberPass.isHidden = false
            specialCharacter.isHidden = false
            let password = (passwordTextField.text ?? "")
            
            let decimalCharacters = CharacterSet.decimalDigits
            let decimalRange = password.rangeOfCharacter(from: decimalCharacters)
            let specialCharactersCheck = CharacterSet(charactersIn: "$@$#!%*?&")
            
            let specialRange = password.rangeOfCharacter(from: specialCharactersCheck)
            specialCharacter.textColor = .systemRed
            eightCharacters.textColor = .systemRed
            numberPass.textColor = .systemRed

            
            if (specialRange != nil){
                specialCharacter.textColor = .systemGreen
            }
            if password.count > 7 {
                eightCharacters.textColor = .systemGreen
            }
            if (decimalRange != nil) {
                numberPass.textColor = .systemGreen
            }
                
            
            
        }
        
    }
    
    func chan (_ textField: UITextField) {
        let password = (passwordTextField.text ?? "")
        let confirmPassword = (confirmPasswordTextField.text ?? "")

        if textField == confirmPasswordTextField ||  textField == passwordTextField{
            if Utilities.isPasswordValid(password) {
                Utilities.styleTextField(passwordTextField, color: UIColor(red: 0, green: 1, blue: 0, alpha: 1))

                if password.elementsEqual(confirmPassword ) {
                        Utilities.styleTextField(confirmPasswordTextField, color: UIColor(red: 0, green: 1, blue: 0, alpha: 1))
                        
                }
                else {
                    Utilities.styleTextField(confirmPasswordTextField, color: UIColor(red: 1, green: 0, blue: 0, alpha: 1))

                }
            }
            else {
                Utilities.styleTextField(confirmPasswordTextField, color: UIColor(red: 1, green: 0, blue: 0, alpha: 1))
                Utilities.styleTextField(passwordTextField, color: UIColor(red: 1, green: 0, blue: 0, alpha: 1))

            }
        }
      }
    
    
    func showError(_ message:String){
        errorLabel.text = message
        errorLabel.alpha = 1
    }
    
    func transitionToHome() {
        let window = view.window
        let homeViewController = storyboard?.instantiateViewController(identifier: "MainVC")
        window?.rootViewController = homeViewController
        window?.makeKeyAndVisible()
    }
}
