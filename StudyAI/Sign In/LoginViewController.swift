//
//  LoginViewController.swift
//  Waited
//
//  Created by Anthony Fasano on 12/14/20.
//
import UIKit
import FirebaseAuth
import FirebaseFirestore

class LoginViewController: UIViewController, UITextFieldDelegate {

    @IBOutlet weak var emailTextField: UITextField!
    @IBOutlet weak var passwordTextField: UITextField!
    @IBOutlet weak var forgotButton: UIButton!
    @IBOutlet weak var loginButton: UIButton!
    @IBOutlet weak var errorLabel: UILabel!
    @IBOutlet weak var activityIndicator: UIActivityIndicatorView!
    private let formCard = UIView()
    private let titleLabel = UILabel()
    private var isAuthenticating = false
    
    override func viewDidLoad() {
        super.viewDidLoad()
        AIcademyTheme.applyBackground(to: view)
        emailTextField.delegate = self
        passwordTextField.delegate = self

        errorLabel.alpha = 0
        Utilities.styleFillButton(loginButton)
        Utilities.styleLinkButton(forgotButton)
        Utilities.styleTextField(emailTextField, color: nil)
        Utilities.styleTextField(passwordTextField, color: nil)
        configureChrome()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let top = max(view.safeAreaInsets.top + 24, emailTextField.frame.minY - 92)
        let height = passwordTextField.frame.maxY - top + 110
        formCard.frame = CGRect(x: 18, y: top, width: view.bounds.width - 36, height: height)
        titleLabel.frame = CGRect(x: formCard.frame.minX + 24, y: formCard.frame.minY + 20, width: formCard.frame.width - 48, height: 36)
        view.sendSubviewToBack(formCard)
    }

    private func configureChrome() {
        AIcademyTheme.styleSurface(formCard)
        view.insertSubview(formCard, at: 1)
        AIcademyTheme.styleTitle(titleLabel, size: 30)
        titleLabel.text = "Welcome back"
        view.addSubview(titleLabel)
        errorLabel.textColor = AIcademyTheme.magenta
    }
    
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
      if textField == emailTextField {
        emailTextField.resignFirstResponder()
        passwordTextField.becomeFirstResponder()
      }
      else if textField == passwordTextField {
            passwordTextField.resignFirstResponder()
      }
        return true
    }
    
    private func setAuthenticating(_ value: Bool) {
        isAuthenticating = value
        loginButton.isEnabled = !value
        forgotButton.isEnabled = !value
        navigationItem.hidesBackButton = value
    }

    @IBAction func forgtoButtonOnTap(_ sender: Any) {
        guard !isAuthenticating else { return }
        let email = (emailTextField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty else {
            errorLabel.text = "Please enter your email address."
            errorLabel.alpha = 1
            return
        }
        setAuthenticating(true)
        errorLabel.alpha = 0
        let indicator = Indicator()
        indicator.alert.title = "Sending reset email..."
        indicator.showIndicator()
        Auth.auth().sendPasswordReset(withEmail: email) { [weak self] error in
            indicator.hideIndicator {
                guard let self else { return }
                self.setAuthenticating(false)
                if let error {
                    self.errorLabel.text = error.localizedDescription
                    self.errorLabel.alpha = 1
                } else {
                    let alert = UIAlertController(title: "Reset Password Email Sent", message: "Please check your email for a password reset link.", preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "OK", style: .default))
                    self.present(alert, animated: true)
                }
            }
        }
    }

    @IBAction func loginOnTap(_ sender: Any) {
        guard !isAuthenticating else { return }
        let email = (emailTextField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let password = passwordTextField.text ?? ""
        guard !email.isEmpty, !password.isEmpty else {
            errorLabel.text = "Please enter email and password."
            errorLabel.alpha = 1
            return
        }
        setAuthenticating(true)
        errorLabel.alpha = 0
        let indicator = Indicator()
        indicator.showIndicator()
        Auth.auth().signIn(withEmail: email, password: password) { [weak self] result, error in
            guard let user = result?.user, error == nil else {
                indicator.hideIndicator {
                    guard let self else { return }
                    self.setAuthenticating(false)
                    self.errorLabel.text = error?.localizedDescription ?? "Unable to sign in. Please try again."
                    self.errorLabel.alpha = 1
                }
                return
            }
            guard Auth.auth().currentUser?.uid == user.uid else {
                indicator.hideIndicator { self?.setAuthenticating(false) }
                return
            }
            // The SwiftUI session owns profile recovery and navigation for its root.
            if AIcademyRuntime.usesSwiftUIRoot {
                indicator.hideIndicator {
                    self?.setAuthenticating(false)
                    guard Auth.auth().currentUser?.uid == user.uid else { return }
                    UserService.getCurrentUser()
                }
                return
            }
            do {
                try StudyFirestorePrivacy.withDatabase { database in
                    guard Auth.auth().currentUser?.uid == user.uid else { throw StudyAIRequestError.accountChanged }
                    database.collection("users").document(user.uid).getDocument { snapshot, error in
                        indicator.hideIndicator {
                            guard let self else { return }
                            self.setAuthenticating(false)
                            guard Auth.auth().currentUser?.uid == user.uid else { return }
                            if let error {
                                self.errorLabel.text = error.localizedDescription
                                self.errorLabel.alpha = 1
                            } else if snapshot?.exists != true {
                                self.errorLabel.text = "Your account is signed in, but its profile is missing. Finish setting up your profile before continuing."
                                self.errorLabel.alpha = 1
                            } else {
                                UserService.getCurrentUser()
                                self.transitionToHome()
                            }
                        }
                    }
                }
            } catch {
                indicator.hideIndicator {
                    guard let self else { return }
                    self.setAuthenticating(false)
                    guard Auth.auth().currentUser?.uid == user.uid else { return }
                    self.errorLabel.text = error.localizedDescription
                    self.errorLabel.alpha = 1
                }
            }
        }
    }

    func transitionToHome() {
        let window = view.window
        let homeViewController = storyboard?.instantiateViewController(identifier: "MainVC")
        window?.rootViewController = homeViewController
        window?.makeKeyAndVisible()
    }
}
