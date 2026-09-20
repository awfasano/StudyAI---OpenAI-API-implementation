//
//  Utilities.swift
//  Waited
//
//  Created by Anthony Fasano on 12/14/20.
//

import Foundation
import UIKit
import SwiftUI
import CoreFoundation
import FirebaseFunctions
import FirebaseAuth
import FirebaseFirestore

enum AIcademyRuntime {
    static var usesSwiftUIRoot = false
}

typealias StudyAIConsentAuthorization = @MainActor (String) async throws -> Void

/// Permission belongs to the signed-in account and this disclosure version.
/// Only an affirmative choice is retained; no study content is stored here.
@MainActor final class StudyAIConsent {
    static let shared = StudyAIConsent()
    static let disclosureVersion = 1
    private let defaults: UserDefaults
    private let userID: () -> String?
    private let prompt: @MainActor (String) async throws -> Bool
    private var pending: (userID: String, id: UUID, task: Task<Bool, Error>)?

    init(defaults: UserDefaults = .standard,
         userID: @escaping () -> String? = { Auth.auth().currentUser?.uid },
         prompt: (@MainActor (String) async throws -> Bool)? = nil) {
        self.defaults = defaults
        self.userID = userID
        self.prompt = prompt ?? { expected in try await Self.presentPermission(userID: expected, currentUserID: userID) }
    }

    func authorize(userID expectedUserID: String) async throws {
        try checkAccount(expectedUserID)
        try Task.checkCancellation()
        if defaults.integer(forKey: key(expectedUserID)) == Self.disclosureVersion { return }
        let operation: (userID: String, id: UUID, task: Task<Bool, Error>)
        if let pending {
            guard pending.userID == expectedUserID else { throw StudyAIRequestError.accountChanged }
            operation = pending
        } else {
            operation = (expectedUserID, UUID(), Task { try await prompt(expectedUserID) })
            pending = operation
        }
        defer { if pending?.id == operation.id { pending = nil } }
        let accepted = try await operation.task.value
        try checkAccount(expectedUserID)
        try Task.checkCancellation()
        guard accepted else { throw StudyAIRequestError.aiPermissionDeclined }
        defaults.set(Self.disclosureVersion, forKey: key(expectedUserID))
    }

    func erase(userID: String) { defaults.removeObject(forKey: key(userID)) }

    private func checkAccount(_ expected: String) throws {
        guard !expected.isEmpty, userID() == expected,
              !AccountDeletionCoordinator.shared.isDeletionPending(userID: expected) else {
            throw StudyAIRequestError.accountChanged
        }
    }

    private func key(_ userID: String) -> String {
        let account = SHA256.hash(data: Data(userID.utf8)).map { String(format: "%02x", $0) }.joined()
        return "studyai.openAIConsent.\(account)"
    }

    private static func presentPermission(userID: String, currentUserID: @escaping () -> String?) async throws -> Bool {
        // A legacy Generate confirmation can still be dismissing. Wait for its
        // transition before presenting so consent cannot disappear underneath it.
        var presenter: UIViewController?
        for _ in 0..<20 {
            guard currentUserID() == userID else { throw StudyAIRequestError.accountChanged }
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let root = scenes.first { $0.activationState == .foregroundActive }?.windows.first { $0.isKeyWindow }?.rootViewController
            var top = root
            while let presented = top?.presentedViewController { top = presented }
            if let top, !(top is UIAlertController), !top.isBeingDismissed, !top.isBeingPresented, top.viewIfLoaded?.window != nil {
                presenter = top
                break
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        guard let presenter else { throw StudyAIRequestError.aiPermissionUnavailable }
        return try await withCheckedThrowingContinuation { continuation in
            let presentation = StudyAIConsentPresentation(continuation: continuation)
            let controller = UIHostingController(rootView: StudyAIConsentView(decision: { presentation.decide($0) }))
            controller.modalPresentationStyle = .formSheet
            controller.isModalInPresentation = true
            presentation.watch(controller: controller, expectedUserID: userID, currentUserID: currentUserID)
            presenter.present(controller, animated: true) { presentation.didAppear = true }
        }
    }
}

private struct StudyAIConsentView: View {
    let decision: (Bool) -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("AI permission").font(.system(.title, design: .rounded).weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text("Allow OpenAI to process your study content?").font(.headline)
                Text("AIcademy sends the content you choose to use—including notes, photos, questions, chat history, and written answers—to OpenAI through our server to generate replies. Avoid including private information about other people.")
                Text("Replies may quote your content. Our server privately caches replies for retries and queues them for deletion after one hour. OpenAI may retain API data for abuse monitoring, usually for up to 30 days, with legal and safety exceptions.")
                Text("This permission applies to AI tools for this account on this device. You can reset it in account settings. Reading and practice remain available without allowing AI processing.")
                Link("Privacy policy", destination: AppConfig.privacyPolicyURL).font(.headline)
                    .frame(minHeight: 44).accessibilityIdentifier("aiConsent.privacy")
            }.padding(24).frame(maxWidth: 650, alignment: .leading).frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                Button("Allow") { decision(true) }.buttonStyle(AIcademyFilledButtonStyle())
                    .accessibilityIdentifier("aiConsent.allow")
                Button("Not now") { decision(false) }.buttonStyle(AIcademyOutlineButtonStyle())
                    .accessibilityIdentifier("aiConsent.decline")
            }.padding(20).frame(maxWidth: 650).frame(maxWidth: .infinity)
                .background(Color.white).overlay(alignment: .top) { Divider() }
        }
        .foregroundColor(Color(uiColor: AIcademyTheme.ink))
        .tint(Color(uiColor: AIcademyTheme.cyan))
        .background(Color(uiColor: AIcademyTheme.softSurface))
    }
}

/// Root replacement and programmatic dismissal do not invoke button actions.
/// Resolve those cases too, so one interrupted prompt cannot block another account.
@MainActor private final class StudyAIConsentPresentation {
    private var continuation: CheckedContinuation<Bool, Error>?
    private var monitor: Task<Void, Never>?
    private weak var controller: UIViewController?
    var didAppear = false
    init(continuation: CheckedContinuation<Bool, Error>) { self.continuation = continuation }
    func finish(_ result: Result<Bool, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        monitor?.cancel()
        monitor = nil
        continuation.resume(with: result)
    }
    func decide(_ accepted: Bool) {
        guard continuation != nil else { return }
        controller?.dismiss(animated: true)
        finish(.success(accepted))
    }
    func watch(controller: UIViewController, expectedUserID: String, currentUserID: @escaping () -> String?) {
        self.controller = controller
        monitor = Task { @MainActor [weak controller] in
            let started = Date()
            while !Task.isCancelled, continuation != nil {
                do { try await Task.sleep(nanoseconds: 200_000_000) } catch { return }
                guard currentUserID() == expectedUserID,
                      !AccountDeletionCoordinator.shared.isDeletionPending(userID: expectedUserID) else {
                    controller?.dismiss(animated: false)
                    finish(.failure(StudyAIRequestError.accountChanged))
                    return
                }
                if didAppear && controller?.viewIfLoaded?.window == nil {
                    finish(.success(false))
                    return
                }
                if !didAppear && Date().timeIntervalSince(started) > 3 {
                    controller?.dismiss(animated: false)
                    finish(.failure(StudyAIRequestError.aiPermissionUnavailable))
                    return
                }
            }
        }
    }
}

enum AIcademyTheme {
    static let ink = UIColor(red: 40/255, green: 37/255, blue: 70/255, alpha: 1)
    static let cyan = UIColor(red: 102/255, green: 84/255, blue: 217/255, alpha: 1)
    static let magenta = UIColor(red: 130/255, green: 64/255, blue: 107/255, alpha: 1)
    static let orange = UIColor(red: 162/255, green: 83/255, blue: 37/255, alpha: 1)
    static let yellow = UIColor(red: 255/255, green: 199/255, blue: 34/255, alpha: 1)
    static let surface = UIColor.white
    static let softSurface = UIColor(red: 247/255, green: 245/255, blue: 253/255, alpha: 1)
    static let border = UIColor(red: 20/255, green: 45/255, blue: 54/255, alpha: 0.10)

    static func applyBackground(to view: UIView) {
        let backgroundTag = 7_321
        if view.viewWithTag(backgroundTag) != nil { return }
        let background = AIcademyBackgroundView(frame: view.bounds)
        background.tag = backgroundTag
        background.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.insertSubview(background, at: 0)
    }

    static func styleSurface(_ view: UIView, tint: UIColor? = nil) {
        view.backgroundColor = surface
        view.layer.cornerRadius = 28
        view.layer.borderWidth = 2
        view.layer.borderColor = (tint ?? border).cgColor
        view.layer.shadowColor = ink.cgColor
        view.layer.shadowOpacity = 0.12
        view.layer.shadowRadius = 18
        view.layer.shadowOffset = CGSize(width: 0, height: 12)
    }

    static func styleTitle(_ label: UILabel, size: CGFloat) {
        label.font = UIFont.systemFont(ofSize: size, weight: .heavy)
        label.textColor = ink
    }

    static func styleSubtitle(_ label: UILabel, size: CGFloat = 16) {
        label.font = UIFont.systemFont(ofSize: size, weight: .semibold)
        label.textColor = ink.withAlphaComponent(0.72)
    }
}

final class AIcademyBackgroundView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = AIcademyTheme.softSurface
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

enum StudyAccessFeature {
    case generator
    case grammar

    var dailyFreeLimit: Int {
        switch self {
        case .generator:
            return 3
        case .grammar:
            return 2
        }
    }

    var counterField: String {
        switch self {
        case .generator:
            return "dailyGenerationCount"
        case .grammar:
            return "dailyGrammarCount"
        }
    }

    var serverName: String { self == .generator ? "generator" : "grammar" }

    var buttonTitle: String {
        switch self {
        case .generator:
            return "Free study sessions"
        case .grammar:
            return "Free grammar passes"
        }
    }
}

struct StudyAccessSnapshot {
    let isPremium: Bool
    let remainingFreeUses: Int
    let dailyLimit: Int
    var errorMessage: String? = nil
    var resetAt: Date? = nil
    var remainingTokens: Int? = nil
    var dailyTokenLimit: Int? = nil

    var canUseFeature: Bool { errorMessage == nil && (remainingTokens == nil || remainingTokens! > 0) && (isPremium || remainingFreeUses > 0) }
    var resetDescription: String {
        guard let resetAt else { return "at the next daily reset" }
        return resetAt.formatted(date: .abbreviated, time: .shortened)
    }
    var allowanceDescription: String {
        let sessions = isPremium ? "Premium study sessions" : "\(remainingFreeUses) of \(dailyLimit) free sessions left"
        guard let remainingTokens, let dailyTokenLimit, dailyTokenLimit > 0 else { return sessions }
        let percentage = Int((Double(remainingTokens) / Double(dailyTokenLimit)) * 100)
        return "\(sessions). Daily AI budget: \(percentage)% remaining. Resets \(resetDescription)."
    }
    var limitMessage: String {
        if let errorMessage { return errorMessage }
        if remainingTokens == 0 { return "Your daily AI budget is used up. It resets \(resetDescription). Your saved material and offline practice remain available." }
        return "Your \(dailyLimit) free sessions for today are used up. They reset \(resetDescription). Premium includes more sessions with a daily fair-use budget."
    }
    var buttonTitle: String {
        if errorMessage != nil { return "Check access" }
        if remainingTokens == 0 { return "Daily AI budget used" }
        return isPremium ? "Premium Active" : "Free: \(remainingFreeUses) Left"
    }
    func confirmMessage(for modeName: String) -> String { errorMessage ?? "Mode: \(modeName)\n\(allowanceDescription)" }

    static func parse(_ value: Any, feature: StudyAccessFeature) throws -> StudyAccessSnapshot {
        guard let data = value as? [String: Any], data["feature"] as? String == feature.serverName,
              let policy = integer(data["policyVersion"]), policy == 2,
              let premium = data["isPremium"] as? NSNumber, CFGetTypeID(premium) == CFBooleanGetTypeID(),
              let dailyLimit = integer(data["dailyLimit"]), dailyLimit > 0, dailyLimit <= 1_000,
              let remaining = integer(data["remainingFreeUses"]), remaining <= dailyLimit,
              let tokens = integer(data["remainingTokens"]),
              let tokenLimit = integer(data["dailyTokenLimit"]), tokenLimit > 0, tokens <= tokenLimit,
              let reset = data["resetAt"] as? NSNumber, CFGetTypeID(reset) != CFBooleanGetTypeID(),
              reset.doubleValue.isFinite, (0...32_503_680_000_000).contains(reset.doubleValue) else { throw StudyAccessError.invalidUsage }
        return StudyAccessSnapshot(isPremium: premium.boolValue, remainingFreeUses: remaining, dailyLimit: dailyLimit,
                                   resetAt: Date(timeIntervalSince1970: reset.doubleValue / 1000), remainingTokens: tokens, dailyTokenLimit: tokenLimit)
    }
    private static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue.isFinite,
              number.doubleValue == Double(number.intValue), number.intValue >= 0 else { return nil }
        return number.intValue
    }
}

enum StudyAccessError: LocalizedError {
    case unavailable, invalidUsage
    var errorDescription: String? {
        switch self {
        case .unavailable: return "We couldn’t check your study access. Check your connection and try again."
        case .invalidUsage: return "Your study allowance could not be read. Please try again before creating more material."
        }
    }
}

/// Small main-queue gate shared by the legacy services. Late SDK callbacks cannot
/// complete an operation twice after its UI deadline has elapsed.
final class StudyCallback<Value>: @unchecked Sendable {
    private var completion: ((Value) -> Void)?
    init(_ completion: @escaping (Value) -> Void) { self.completion = completion }
    func finish(_ value: Value) {
        DispatchQueue.main.async {
            guard let completion = self.completion else { return }
            self.completion = nil
            completion(value)
        }
    }
}

enum StudyUsagePolicy {
    static func count(in data: [String: Any], feature: StudyAccessFeature, today: String) throws -> Int {
        if let stored = data["dailyUsageDate"] {
            guard let date = stored as? String,
                  date.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else { throw StudyAccessError.invalidUsage }
        }
        guard data["dailyUsageDate"] as? String == today else { return 0 }
        guard let raw = data[feature.counterField] else { return 0 }
        guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              number.doubleValue.isFinite, number.doubleValue == Double(number.intValue), number.intValue >= 0 else {
            throw StudyAccessError.invalidUsage
        }
        return min(number.intValue, feature.dailyFreeLimit)
    }

    static func update(in data: [String: Any], feature: StudyAccessFeature, today: String) throws -> [String: Any] {
        let count = try count(in: data, feature: feature, today: today)
        var update: [String: Any] = ["dailyUsageDate": today, feature.counterField: min(feature.dailyFreeLimit, count + 1)]
        if data["dailyUsageDate"] as? String != today {
            let other = feature == .generator ? StudyAccessFeature.grammar : .generator
            update[other.counterField] = 0
        }
        return update
    }

    static func todayKey(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

final class StudyAccessManager {
    typealias Callable = _MessageService.Callable
    static let shared = StudyAccessManager()
    private let userID: () -> String?
    private let call: Callable

    init(userID: @escaping () -> String? = { Auth.auth().currentUser?.uid }, call: Callable? = nil) {
        self.userID = userID
        self.call = call ?? { endpoint, payload, completion in
            let callable = Functions.functions().httpsCallable(endpoint)
            callable.timeoutInterval = 20
            callable.call(payload) { result, error in
                if let error { completion(.failure(error)) }
                else if let value = result?.data { completion(.success(value)) }
                else { completion(.failure(StudyAccessError.unavailable)) }
            }
        }
    }

    func accessSnapshot(for feature: StudyAccessFeature, refreshBilling: Bool = false, completion: @escaping (StudyAccessSnapshot) -> Void) {
        let requestedUserID = userID()
        func denied(_ error: Error) -> StudyAccessSnapshot {
            StudyAccessSnapshot(isPremium: false, remainingFreeUses: 0, dailyLimit: feature.dailyFreeLimit,
                                errorMessage: StudyAIErrorMessage.message(for: error) ?? error.localizedDescription)
        }
        let callback = StudyCallback<StudyAccessSnapshot> { snapshot in
            completion(self.userID() == requestedUserID ? snapshot : denied(StudyAIRequestError.accountChanged))
        }
        guard let uid = requestedUserID, !uid.isEmpty else { callback.finish(denied(StudyAIRequestError.signInRequired)); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 22) { callback.finish(denied(StudyAccessError.unavailable)) }
        call("getStudyAccess", ["feature": feature.serverName, "refreshBilling": refreshBilling, "expectedUserID": uid]) { result in
            guard self.userID() == uid else { callback.finish(denied(StudyAIRequestError.accountChanged)); return }
            do { callback.finish(try StudyAccessSnapshot.parse(result.get(), feature: feature)) }
            catch { callback.finish(denied(error)) }
        }
    }

    func syncBilling(completion: @escaping (Result<StudyAccessSnapshot, Error>) -> Void) {
        let uid = userID()
        let callback = StudyCallback<Result<StudyAccessSnapshot, Error>> { result in
            completion(self.userID() == uid ? result : .failure(StudyAIRequestError.accountChanged))
        }
        guard let uid, !uid.isEmpty else { callback.finish(.failure(StudyAIRequestError.signInRequired)); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 22) { callback.finish(.failure(StudyAccessError.unavailable)) }
        call("syncStudyBilling", ["expectedUserID": uid]) { result in
            do {
                guard self.userID() == uid else { throw StudyAIRequestError.accountChanged }
                guard let pair = try result.get() as? [String: Any], let generator = pair["generator"], let grammar = pair["grammar"] else { throw StudyAccessError.invalidUsage }
                let snapshot = try StudyAccessSnapshot.parse(generator, feature: .generator)
                let other = try StudyAccessSnapshot.parse(grammar, feature: .grammar)
                guard snapshot.isPremium == other.isPremium else { throw StudyAccessError.invalidUsage }
                callback.finish(.success(snapshot))
            } catch { callback.finish(.failure(error)) }
        }
    }

    // The AI callable reserves and settles usage. Retained as an account-checked
    // compatibility hook so older controllers never write allowance fields.
    func recordSuccessfulUse(for feature: StudyAccessFeature, expectedUserID: String? = nil,
                             completion: ((Result<Void, Error>) -> Void)? = nil) {
        let uid = userID()
        DispatchQueue.main.async {
            guard let uid, !uid.isEmpty else { completion?(.failure(StudyAIRequestError.signInRequired)); return }
            guard self.userID() == uid, expectedUserID == nil || expectedUserID == uid else { completion?(.failure(StudyAIRequestError.accountChanged)); return }
            completion?(.success(()))
        }
    }
}

class Utilities {
    
    
    static func styleTextField(_ textfield:UITextField, color: UIColor?){
        textfield.borderStyle = .none
        textfield.backgroundColor = AIcademyTheme.softSurface
        textfield.layer.cornerRadius = 18
        textfield.layer.borderWidth = 2
        textfield.layer.borderColor = (color ?? AIcademyTheme.border).cgColor
        textfield.layer.shadowColor = AIcademyTheme.ink.cgColor
        textfield.layer.shadowOpacity = 0.06
        textfield.layer.shadowRadius = 12
        textfield.layer.shadowOffset = CGSize(width: 0, height: 6)
        let padding = UIView(frame: CGRect(x: 0, y: 0, width: 16, height: 1))
        textfield.leftView = padding
        textfield.leftViewMode = .always
    }

    static func styleTextView(_ textView: UITextView, color: UIColor?) {
        textView.backgroundColor = AIcademyTheme.softSurface
        textView.layer.cornerRadius = 22
        textView.layer.borderWidth = 2
        textView.layer.borderColor = (color ?? AIcademyTheme.border).cgColor
        textView.layer.shadowColor = AIcademyTheme.ink.cgColor
        textView.layer.shadowOpacity = 0.06
        textView.layer.shadowRadius = 12
        textView.layer.shadowOffset = CGSize(width: 0, height: 6)
        textView.textContainerInset = UIEdgeInsets(top: 16, left: 12, bottom: 16, right: 12)
        textView.textColor = AIcademyTheme.ink
    }
    
    static func styleFillButton(_ button:UIButton) {
        button.backgroundColor = AIcademyTheme.ink
        button.setTitleColor(.white, for: .normal)
        button.layer.cornerRadius = button.frame.height/2
        if button.layer.cornerRadius == 0 { button.layer.cornerRadius = 20 }
        button.layer.borderWidth = 2
        button.layer.borderColor = AIcademyTheme.ink.cgColor
        button.layer.shadowColor = AIcademyTheme.magenta.cgColor
        button.layer.shadowOpacity = 0.2
        button.layer.shadowRadius = 14
        button.layer.shadowOffset = CGSize(width: 0, height: 10)
        button.tintColor = UIColor.white
        
    }
    static func styleFillButton2(_ button:UIButton, color: UIColor) {
        button.backgroundColor = color
        button.setTitleColor(.white, for: .normal)
        button.layer.cornerRadius = button.frame.height/2
        if button.layer.cornerRadius == 0 { button.layer.cornerRadius = 20 }
        button.layer.borderWidth = 2
        button.layer.borderColor = AIcademyTheme.ink.cgColor
        button.layer.shadowColor = AIcademyTheme.orange.cgColor
        button.layer.shadowOpacity = 0.18
        button.layer.shadowRadius = 14
        button.layer.shadowOffset = CGSize(width: 0, height: 10)
        button.tintColor = UIColor.white

        
    }
    
    static func styleHollowButton(_ button: UIButton) {
        button.layer.borderWidth = 2
        button.backgroundColor = AIcademyTheme.surface
        button.layer.borderColor = AIcademyTheme.ink.cgColor
        button.layer.cornerRadius = button.frame.height/2
        if button.layer.cornerRadius == 0 { button.layer.cornerRadius = 20 }
        button.setTitleColor(AIcademyTheme.ink, for: .normal)
        button.tintColor = AIcademyTheme.ink
    }

    static func styleLinkButton(_ button: UIButton) {
        button.setTitleColor(AIcademyTheme.magenta, for: .normal)
        button.tintColor = AIcademyTheme.magenta
    }

    static func applyHeroImage(_ imageView: UIImageView) {
        imageView.image = UIImage(named: "appicon.jpeg")
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = AIcademyTheme.surface
        imageView.layer.cornerRadius = 28
        imageView.layer.borderWidth = 2
        imageView.layer.borderColor = AIcademyTheme.border.cgColor
        imageView.layer.shadowColor = AIcademyTheme.ink.cgColor
        imageView.layer.shadowOpacity = 0.14
        imageView.layer.shadowRadius = 18
        imageView.layer.shadowOffset = CGSize(width: 0, height: 12)
    }
    
    static func isPasswordValid(_ password : String) -> Bool {
        let passwordTest = NSPredicate(format: "SELF MATCHES %@", "^(?=.*[a-z])(?=.*[$@$#!%*?&])[A-Za-z\\d$@$#!%*?&]{8,}")
        return passwordTest.evaluate(with: password)
    }
}


public protocol ImagePickerDelegate: AnyObject {
    func didSelect(image: UIImage?)
}



open class ImagePicker: NSObject {

    private let pickerController: UIImagePickerController
    private weak var presentationController: UIViewController?
    private weak var delegate: ImagePickerDelegate?

    public init(presentationController: UIViewController, delegate: ImagePickerDelegate) {
        self.pickerController = UIImagePickerController()

        super.init()

        self.presentationController = presentationController
        self.delegate = delegate

        self.pickerController.delegate = self
        self.pickerController.allowsEditing = true
        self.pickerController.mediaTypes = ["public.image"]
    }

    private func action(for type: UIImagePickerController.SourceType, title: String) -> UIAlertAction? {
        guard UIImagePickerController.isSourceTypeAvailable(type) else {
            return nil
        }

        return UIAlertAction(title: title, style: .default) { [unowned self] _ in
            self.pickerController.sourceType = type
            self.presentationController?.present(self.pickerController, animated: true)
        }
    }

    public func present(from sourceView: UIView) {

        let alertController = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)

        if let action = self.action(for: .camera, title: "Take photo") {
            alertController.addAction(action)
        }
        if let action = self.action(for: .savedPhotosAlbum, title: "Camera roll") {
            alertController.addAction(action)
        }
        if let action = self.action(for: .photoLibrary, title: "Photo library") {
            alertController.addAction(action)
        }

        alertController.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))

        if UIDevice.current.userInterfaceIdiom == .pad {
            alertController.popoverPresentationController?.sourceView = sourceView
            alertController.popoverPresentationController?.sourceRect = sourceView.bounds
            alertController.popoverPresentationController?.permittedArrowDirections = [.down, .up]
        }

        self.presentationController?.present(alertController, animated: true)
    }

    private func pickerController(_ controller: UIImagePickerController, didSelect image: UIImage?) {
        controller.dismiss(animated: true, completion: nil)

        self.delegate?.didSelect(image: image)
    }
}

extension ImagePicker: UIImagePickerControllerDelegate {

    public func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        self.pickerController(picker, didSelect: nil)
    }

    public func imagePickerController(_ picker: UIImagePickerController,
                                      didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        guard let image = info[.editedImage] as? UIImage else {
            return self.pickerController(picker, didSelect: nil)
        }
        self.pickerController(picker, didSelect: image)
    }
}

extension ImagePicker: UINavigationControllerDelegate {

}

// Generated and saved study material is untrusted. Reconstruct a small formatting
// vocabulary instead of loading model-provided markup, attributes, or scripts.
import WebKit

enum StudyContentRenderer {
    enum Format {
        case html
        case formulaText
    }

    static func escapedText(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    static func sanitizedFragment(_ source: String, expandDetails: Bool = false) -> String {
        let allowed: Set<String> = [
            "p", "div", "span", "section", "article", "header", "footer", "main",
            "h1", "h2", "h3", "h4", "h5", "h6", "strong", "b", "em", "i", "u", "s",
            "small", "mark", "sub", "sup", "br", "hr", "ul", "ol", "li", "blockquote",
            "pre", "code", "table", "thead", "tbody", "tfoot", "tr", "th", "td",
            "caption", "dl", "dt", "dd", "details", "summary"
        ]
        let suppressed: Set<String> = ["head", "script", "style", "iframe", "object", "template", "svg", "math", "noscript"]
        var suppressionStack: [String] = []
        var output = ""
        var cursor = source.startIndex
        // Scan each character at most a fixed number of times. Unclosed tags are
        // escaped rather than handed to the browser's error-recovery parser.
        while cursor < source.endIndex {
            guard let opening = source[cursor...].firstIndex(of: "<") else {
                if suppressionStack.isEmpty { output += escapedText(String(source[cursor...])) }
                break
            }
            if suppressionStack.isEmpty { output += escapedText(String(source[cursor..<opening])) }
            if source[opening...].hasPrefix("<!--") {
                guard let commentEnd = source[opening...].range(of: "-->") else { break }
                cursor = commentEnd.upperBound
                continue
            }
            guard let closing = source[opening...].firstIndex(of: ">") else {
                if suppressionStack.isEmpty { output += escapedText(String(source[opening...])) }
                break
            }
            cursor = source.index(after: closing)
            let rawToken = source[source.index(after: opening)..<closing]
            guard rawToken.first?.isWhitespace != true else {
                if suppressionStack.isEmpty { output += escapedText(String(source[opening..<cursor])) }
                continue
            }
            var token = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
            if token.hasPrefix("!") || token.hasPrefix("?") { continue }
            let isClosing = token.hasPrefix("/")
            if isClosing { token.removeFirst() }
            guard let first = token.unicodeScalars.first,
                  (65...90).contains(first.value) || (97...122).contains(first.value) else {
                if suppressionStack.isEmpty { output += escapedText(String(source[opening..<cursor])) }
                continue
            }
            let name = String(token.prefix { character in
                character.unicodeScalars.count == 1 && character.unicodeScalars.allSatisfy {
                    (65...90).contains($0.value) || (97...122).contains($0.value) || (48...57).contains($0.value)
                }
            }).lowercased()
            let suffix = token.dropFirst(name.count)
            guard !name.isEmpty, suffix.isEmpty || suffix.first?.isWhitespace == true || suffix.first == "/" else {
                if suppressionStack.isEmpty { output += escapedText(String(source[opening..<cursor])) }
                continue
            }
            if !suppressionStack.isEmpty {
                if isClosing, let index = suppressionStack.lastIndex(of: name) {
                    suppressionStack.removeSubrange(index...)
                } else if !isClosing, suppressed.contains(name), !token.hasSuffix("/"), suppressionStack.count < 32 {
                    suppressionStack.append(name)
                }
                continue
            }
            if suppressed.contains(name) {
                if !isClosing, !token.hasSuffix("/") { suppressionStack.append(name) }
                continue
            }
            guard allowed.contains(name) else { continue }
            let safeName: String
            if expandDetails && name == "details" { safeName = "section" }
            else if expandDetails && name == "summary" { safeName = "h3" }
            else { safeName = name }
            if name == "br" || name == "hr" {
                if !isClosing { output += "<\(safeName)>" }
            } else {
                output += isClosing ? "</\(safeName)>" : "<\(safeName)>"
            }
        }
        return output
    }

    static func htmlDocument(content: String, format: Format, forPrint: Bool = false) -> String {
        let body: String
        switch format {
        case .html:
            body = sanitizedFragment(content, expandDetails: forPrint)
        case .formulaText:
            // TeX remains data: it is escaped into text, never JavaScript or HTML.
            // If the pinned renderer cannot load, readable notation remains visible.
            body = "<div class=\"formula-text\">\(escapedText(content))</div>"
        }
        let mathScripts: String
        let scriptPolicy: String
        let fontPolicy: String
        if format == .formulaText {
            scriptPolicy = "'nonce-studyai-math-configuration' studyai-math://renderer/MathJax/tex-chtml.js"
            fontPolicy = "studyai-math://renderer/MathJax/output/chtml/fonts/woff-v2/"
            mathScripts = #"""
            <script nonce="studyai-math-configuration">
            window.MathJax = {
              tex: {inlineMath: [['$', '$'], ['\\(', '\\)']], packages: ['base', 'ams', 'newcommand', 'configmacros'], maxMacros: 1000, maxBuffer: 10000},
              loader: {load: [], paths: {mathjax: 'studyai-math://renderer/MathJax'}},
              options: {enableMenu: false},
              chtml: {fontURL: 'studyai-math://renderer/MathJax/output/chtml/fonts/woff-v2'}
            };
            </script>
            <script defer src="studyai-math://renderer/MathJax/tex-chtml.js"></script>
            """#
        } else {
            scriptPolicy = "'none'"
            fontPolicy = "'none'"
            mathScripts = ""
        }
        return """
        <!doctype html><html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src \(scriptPolicy); style-src 'unsafe-inline'; img-src 'none'; font-src \(fontPolicy); connect-src 'none'; frame-src 'none'; object-src 'none'; media-src 'none'; base-uri 'none'; form-action 'none'">
        <title>Study material</title>
        <style>
        :root { color-scheme: light; }
        body { margin: 20px; color: #282546; background: white; font: 18px/1.55 -apple-system, Helvetica, sans-serif; overflow-wrap: anywhere; }
        h1,h2,h3,h4,h5,h6 { line-height: 1.25; }
        p,div,section,article { margin-bottom: 12px; }
        table { border-collapse: collapse; max-width: 100%; }
        th,td { border: 1px solid #d7d1e6; padding: 8px; text-align: left; }
        pre,code,.formula-text { white-space: pre-wrap; overflow-wrap: anywhere; }
        details { border: 1px solid #d7d1e6; border-radius: 12px; margin: 12px 0; padding: 14px; }
        summary { cursor: pointer; font-weight: 700; }
        @media print { body { margin: 0; font-size: 12pt; } section,details,tr { break-inside: avoid; } }
        </style>\(mathScripts)</head><body>\(body)</body></html>
        """
    }

    static func allowsNavigation(to url: URL?, isMainFrame: Bool, isInitialLoad: Bool) -> Bool {
        isInitialLoad && isMainFrame && ["about:blank", StudyMathAssetHandler.documentURL.absoluteString].contains(url?.absoluteString ?? "")
    }
}

import CryptoKit

/// Serves only the in-memory document and integrity-checked, bundled MathJax
/// assets. No file URL, arbitrary bundle path, HTTP redirect, or network fetch.
final class StudyMathAssetHandler: NSObject, WKURLSchemeHandler {
    static let documentURL = URL(string: "studyai-math://renderer/document")!
    private struct Manifest: Decodable { let version: String; let files: [String: String] }
    private let document: Data
    private let root: URL?
    private let files: [String: String]
    private(set) var servedPaths: [String] = []

    init(document: String, bundle: Bundle = .main) {
        self.document = Data(document.utf8)
        root = bundle.url(forResource: "MathJax", withExtension: nil)
        if let root, let data = try? Data(contentsOf: root.appendingPathComponent("MANIFEST.json")),
           data.count <= 20_000, let manifest = try? JSONDecoder().decode(Manifest.self, from: data), manifest.version == "3.2.2" {
            files = manifest.files
        } else { files = [:] }
        super.init()
    }

    func asset(for url: URL) throws -> (data: Data, mimeType: String) {
        guard url.scheme == "studyai-math", url.host == "renderer", url.user == nil, url.password == nil,
              url.port == nil, url.query == nil, url.fragment == nil else { throw URLError(.unsupportedURL) }
        if url == Self.documentURL { return (document, "text/html") }
        guard url.path.hasPrefix("/MathJax/"), let root else { throw URLError(.fileDoesNotExist) }
        let name = String(url.path.dropFirst("/MathJax/".count))
        guard !name.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }),
              let digest = files[name], digest.count == 64,
              name == "tex-chtml.js" || (name.hasPrefix("output/chtml/fonts/woff-v2/") && name.hasSuffix(".woff"))
        else { throw URLError(.noPermissionsToReadFile) }
        let file = root.appendingPathComponent(name).resolvingSymlinksInPath()
        guard file.path.hasPrefix(root.resolvingSymlinksInPath().path + "/"),
              let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 2_000_000 else { throw URLError(.dataLengthExceedsMaximum) }
        let data = try Data(contentsOf: file)
        guard SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == digest else { throw URLError(.cannotDecodeContentData) }
        return (data, name.hasSuffix(".js") ? "application/javascript" : "font/woff")
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        do {
            guard let url = urlSchemeTask.request.url else { throw URLError(.badURL) }
            let value = try asset(for: url)
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
                "Content-Type": value.mimeType, "Content-Length": String(value.data.count),
                "Access-Control-Allow-Origin": "*", "X-Content-Type-Options": "nosniff", "Cache-Control": "no-store"
            ])!
            servedPaths.append(url.path)
            urlSchemeTask.didReceive(response)
            urlSchemeTask.didReceive(value.data)
            urlSchemeTask.didFinish()
        } catch { urlSchemeTask.didFailWithError(error) }
    }
    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}
}

/// All navigation and browser state are isolated from generated study content.
final class StudyContentWebView: WKWebView, WKNavigationDelegate {
    var onHeightChange: ((CGFloat) -> Void)?
    private(set) var isReadyForExport = false
    let mathAssets: StudyMathAssetHandler
    private let format: StudyContentRenderer.Format
    private var isInitialLoad = true
    private var sizeObservation: NSKeyValueObservation?

    init(content: String, format: StudyContentRenderer.Format) {
        self.format = format
        mathAssets = StudyMathAssetHandler(document: StudyContentRenderer.htmlDocument(content: content, format: format))
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(mathAssets, forURLScheme: "studyai-math")
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = format == .formulaText
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.dataDetectorTypes = []
        super.init(frame: .zero, configuration: configuration)
        navigationDelegate = self
        allowsLinkPreview = false
        scrollView.isScrollEnabled = true
        sizeObservation = scrollView.observe(\.contentSize, options: [.new]) { [weak self] scrollView, _ in
            self?.reportHeight(scrollView.contentSize.height)
        }
        load(URLRequest(url: StudyMathAssetHandler.documentURL))
    }

    required init?(coder: NSCoder) { return nil }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let allowed = StudyContentRenderer.allowsNavigation(
            to: navigationAction.request.url,
            isMainFrame: navigationAction.targetFrame?.isMainFrame == true,
            isInitialLoad: isInitialLoad && navigationAction.navigationType == .other
        )
        if allowed { isInitialLoad = false }
        decisionHandler(allowed ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if format == .formulaText {
            callAsyncJavaScript("""
                await MathJax.startup.promise;
                if (document.querySelector('mjx-container')) {
                  // FontFaceSet.ready also resolves after a failed font request.
                  // Loading the main face explicitly rejects missing local assets.
                  document.documentElement.getBoundingClientRect();
                  const main = await document.fonts.load('18px MJXTEX', 'x');
                  await document.fonts.ready;
                  if (!main.length || Array.from(document.fonts).some(font => font.status === 'error')) {
                    throw new Error('Bundled math fonts could not load.');
                  }
                }
                return document.documentElement.scrollHeight;
                """, arguments: [:], in: nil, in: .page) { [weak self] result in
                guard let self else { return }
                if case .success(let height) = result {
                    self.isReadyForExport = true
                    self.reportHeight(CGFloat((height as? NSNumber)?.doubleValue ?? 350))
                }
            }
        } else { isReadyForExport = true }
        // This fixed application script is permitted while page scripts remain
        // disabled. Model output is never interpolated into evaluated JavaScript.
        evaluateJavaScript("document.documentElement.scrollHeight") { [weak self] value, _ in
            self?.reportHeight(CGFloat((value as? NSNumber)?.doubleValue ?? 350))
        }
    }

    private func reportHeight(_ height: CGFloat) {
        guard height.isFinite else { return }
        onHeightChange?(min(max(height, 350), 20_000))
    }
}
