//
//  Utilities.swift
//  Waited
//
//  Created by Anthony Fasano on 12/14/20.
//

import Foundation
import UIKit
import CoreFoundation
import FirebaseAuth
import FirebaseFirestore

enum AIcademyRuntime {
    static var usesSwiftUIRoot = false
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

    var canUseFeature: Bool { errorMessage == nil && (isPremium || remainingFreeUses > 0) }
    var buttonTitle: String {
        if errorMessage != nil { return "Check access" }
        return isPremium ? "Premium Active" : "Free: \(remainingFreeUses) Left"
    }

    func confirmMessage(for modeName: String) -> String {
        if let errorMessage { return errorMessage }
        if isPremium { return "Mode: \(modeName)\nPlan: Premium\nCreate your next study set" }
        return "Mode: \(modeName)\nPlan: Free\nThis will use 1 of your \(dailyLimit) daily free sessions. Remaining right now: \(remainingFreeUses)"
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
final class StudyCallback<Value> {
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
    typealias PremiumCheck = (@escaping (Result<Bool, Error>) -> Void) -> Void
    typealias UsageRead = (String, @escaping (Result<[String: Any], Error>) -> Void) -> Void
    typealias UsageUpdate = (String, StudyAccessFeature, String, @escaping (Result<Void, Error>) -> Void) -> Void
    static let shared = StudyAccessManager()
    private let userID: () -> String?
    private let premium: PremiumCheck
    private let readUsage: UsageRead
    private let updateUsage: UsageUpdate
    private let today: () -> String

    init(userID: @escaping () -> String? = { Auth.auth().currentUser?.uid },
         premium: @escaping PremiumCheck = { IAPManager.shared.subscriptionStatus(completion: $0) },
         readUsage: UsageRead? = nil, updateUsage: UsageUpdate? = nil,
         today: @escaping () -> String = { StudyUsagePolicy.todayKey() }) {
        self.userID = userID
        self.premium = premium
        self.today = today
        self.readUsage = readUsage ?? { uid, completion in
            Firestore.firestore().collection("users").document(uid).getDocument { snapshot, error in
                if let error { completion(.failure(error)) }
                else if let data = snapshot?.data() { completion(.success(data)) }
                else { completion(.failure(StudyAccessError.unavailable)) }
            }
        }
        self.updateUsage = updateUsage ?? { uid, feature, today, completion in
            let database = Firestore.firestore()
            let reference = database.collection("users").document(uid)
            database.runTransaction({ transaction, errorPointer -> Any? in
                do {
                    guard Auth.auth().currentUser?.uid == uid else { throw StudyAIRequestError.accountChanged }
                    let snapshot = try transaction.getDocument(reference)
                    guard let data = snapshot.data() else { throw StudyAccessError.unavailable }
                    let update = try StudyUsagePolicy.update(in: data, feature: feature, today: today)
                    transaction.setData(update, forDocument: reference, merge: true)
                } catch { errorPointer?.pointee = error as NSError }
                return nil
            }) { _, error in
                if let error { completion(.failure(error)) } else { completion(.success(())) }
            }
        }
    }

    func accessSnapshot(for feature: StudyAccessFeature, completion: @escaping (StudyAccessSnapshot) -> Void) {
        let requestedUserID = userID()
        func denied(_ error: Error) -> StudyAccessSnapshot {
            StudyAccessSnapshot(isPremium: false, remainingFreeUses: 0, dailyLimit: feature.dailyFreeLimit, errorMessage: error.localizedDescription)
        }
        let callback = StudyCallback<StudyAccessSnapshot> { snapshot in
            completion(self.userID() == requestedUserID ? snapshot : denied(StudyAIRequestError.accountChanged))
        }
        guard let uid = requestedUserID, !uid.isEmpty else { callback.finish(denied(StudyAIRequestError.signInRequired)); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { callback.finish(denied(StudyAccessError.unavailable)) }
        premium { result in
            guard self.userID() == uid else { callback.finish(denied(StudyAIRequestError.accountChanged)); return }
            switch result {
            case .failure: callback.finish(denied(StudyAccessError.unavailable))
            case .success(true):
                callback.finish(StudyAccessSnapshot(isPremium: true, remainingFreeUses: feature.dailyFreeLimit, dailyLimit: feature.dailyFreeLimit))
            case .success(false):
                self.readUsage(uid) { result in
                    guard self.userID() == uid else { callback.finish(denied(StudyAIRequestError.accountChanged)); return }
                    do {
                        let data = try result.get()
                        let count = try StudyUsagePolicy.count(in: data, feature: feature, today: self.today())
                        callback.finish(StudyAccessSnapshot(isPremium: false, remainingFreeUses: feature.dailyFreeLimit - count, dailyLimit: feature.dailyFreeLimit))
                    } catch { callback.finish(denied(StudyAccessError.unavailable)) }
                }
            }
        }
    }

    func recordSuccessfulUse(for feature: StudyAccessFeature, expectedUserID: String? = nil,
                             completion: ((Result<Void, Error>) -> Void)? = nil) {
        let requestedUserID = userID()
        let callback = StudyCallback<Result<Void, Error>> { result in
            completion?(self.userID() == requestedUserID ? result : .failure(StudyAIRequestError.accountChanged))
        }
        guard let uid = requestedUserID, !uid.isEmpty else { callback.finish(.failure(StudyAIRequestError.signInRequired)); return }
        guard expectedUserID == nil || expectedUserID == uid else { callback.finish(.failure(StudyAIRequestError.accountChanged)); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { callback.finish(.failure(StudyAccessError.unavailable)) }
        premium { result in
            guard self.userID() == uid else { callback.finish(.failure(StudyAIRequestError.accountChanged)); return }
            switch result {
            case .failure(let error): callback.finish(.failure(error))
            case .success(true): callback.finish(.success(()))
            case .success(false):
                self.updateUsage(uid, feature, self.today()) { result in
                    guard self.userID() == uid else { callback.finish(.failure(StudyAIRequestError.accountChanged)); return }
                    callback.finish(result)
                }
            }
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
            scriptPolicy = "'nonce-studyai-math-configuration' https://cdn.jsdelivr.net/npm/mathjax@3.2.2/es5/tex-chtml.js"
            fontPolicy = "https://cdn.jsdelivr.net/npm/mathjax@3.2.2/es5/output/chtml/fonts/woff-v2/"
            mathScripts = #"""
            <script nonce="studyai-math-configuration">
            window.MathJax = {
              tex: {inlineMath: [['$', '$'], ['\\(', '\\)']], packages: ['base', 'ams', 'newcommand', 'configmacros'], maxMacros: 1000, maxBuffer: 10000},
              loader: {load: []},
              options: {enableMenu: false},
              chtml: {fontURL: 'https://cdn.jsdelivr.net/npm/mathjax@3.2.2/es5/output/chtml/fonts/woff-v2/'}
            };
            </script>
            <script defer src="https://cdn.jsdelivr.net/npm/mathjax@3.2.2/es5/tex-chtml.js"></script>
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
        isInitialLoad && isMainFrame && url?.absoluteString == "about:blank"
    }
}

/// All navigation and browser state are isolated from generated study content.
final class StudyContentWebView: WKWebView, WKNavigationDelegate {
    var onHeightChange: ((CGFloat) -> Void)?
    private var isInitialLoad = true
    private var sizeObservation: NSKeyValueObservation?

    init(content: String, format: StudyContentRenderer.Format) {
        let configuration = WKWebViewConfiguration()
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
        loadHTMLString(StudyContentRenderer.htmlDocument(content: content, format: format), baseURL: nil)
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
