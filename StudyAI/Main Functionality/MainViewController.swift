//
//  MainViewController.swift
//  StudyAI
//
//  Created by Anthony Fasano on 3/15/23.
//

import UIKit
import WebKit
import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions

class MainViewController: UIViewController, UITextFieldDelegate, UITextViewDelegate, reloadDelegate, UICollectionViewDelegate,UICollectionViewDataSource, WKNavigationDelegate,reloadUserDelegate {
    private let heroTag = 9_201
    private let resultsCardTag = 9_202
    var initialTopic = ""
    var apCourse: APStudyCourse?
    private var isGenerating = false
    private var generatedContent = ""
    private let topicCharacterLimit = 200

    func reload() {
        refreshAccessButton()
    }
    
    func reload(success: Bool) {
        if !success {
            let alertController = UIAlertController(title: "Error", message: "Unable to save your information to your Past Questions.", preferredStyle: .alert)
            let action = UIAlertAction(title: "OK", style: .default)
            alertController.addAction(action)
            self.present(alertController, animated: true, completion: nil)
        }
        else {
    
        }
    }    
    @IBOutlet weak var scrollView: UIScrollView!
    var activeTextView: UITextView?
    var activeTextField: UITextField?

    @IBOutlet weak var chatButton: UIButton!
    @IBOutlet weak var tokensButton: UIButton!
    
    @IBOutlet weak var bottomCharRemainingConstraint: NSLayoutConstraint!
    @IBOutlet weak var topCharRemainingConstraint: NSLayoutConstraint!
    @IBOutlet weak var textStackViewBottomConstraint: NSLayoutConstraint!
    @IBOutlet weak var numberOfCharacters: UILabel!
    @IBOutlet weak var collectionView: UICollectionView!
    @IBOutlet weak var button: UIButton!
    @IBOutlet weak var stackViewHgt: NSLayoutConstraint!
    @IBOutlet weak var stackView: UIStackView!
    @IBOutlet weak var contentView: UIView!
    @IBOutlet weak var textField: UITextField!
    @IBOutlet weak var toggleGPTType: UIBarButtonItem!
    var switchCase = ""
    @IBOutlet weak var textStackView: UIStackView!
    enum GenerationMode {
        case fast, deep
        var title: String { self == .fast ? "Fast mode" : "Deep mode" }
        var outputBudget: Int { self == .fast ? 4_000 : 8_000 }
    }
    // Modes retain their existing response budgets; both use the configured model.
    var generationMode: GenerationMode = .fast {
        didSet { updateGenerationModeLabels() }
    }
    private weak var generationModePill: UILabel?

    private func updateGenerationModeLabels() {
        toggleGPTType?.title = generationMode.title
        toggleGPTType?.accessibilityHint = "Changes the response length. Both modes use \(AppConfig.aiModelDisplayName)."
        generationModePill?.text = " \(apCourse?.shortTitle ?? subject ?? "Study") • \(generationMode.title) "
    }
    var activityView: UIActivityIndicatorView?

    let indicatorInitial = Indicator()

    @IBOutlet weak var helpButton: UIButton!
    
    var systemString = ""
    
    var subject:String?
    var uiColor:UIColor?
    var field:String?
    var canSubmit = false
    var typeOfQuestion:[String]?
    var questionTypes:[String:[String]]? = [:]
    var questionTypesForDatabse:String?
    var useDictionary:[String:[String]] = [:]
    var keys:[String] = []
    var question = ""

    let flashcardString = "Create flashcards using semantic HTML only: <details><summary>Vocabulary word</summary><p>Definition and example</p></details>. Each card reveals the answer when tapped. Use no JavaScript, CSS, attributes, or remote resources. Return only the HTML body content."
    
    let mcString = """
    Write multiple choice questions using semantic HTML only. Each question
    has four options in an ordered list, followed by <details><summary>Show
    answer</summary><p>Correct answer and explanation</p></details>. Use no
    JavaScript, CSS, attributes, or remote resources. Return only HTML body content.
    In each answer, repeat the full correct option text before explaining it.
    Do not identify answers by letters, numbers, or list positions; the app controls list formatting.
    """
    
    let mathDitionary:[String:[String]] = [
        "5 Multiple Choice":["Write five multiple choice questions about "],
        "10 Multiple Choice":["Create ten multiple choice questions that shows answers at the very bottom using MathJax to write the content"],
        "15 Multiple Choice":["Create fifteen original multiple choice questions, each with four options, followed by answers and brief explanations at the bottom using MathJax to write the content, about "],
        "20 Multiple Choice":["Create twenty original multiple choice questions, each with four options, followed by answers and brief explanations at the bottom using MathJax to write the content, about "],
        "5 Flashcards":["Write five flashcards about "],
        "Practice Problems":["Write 5 practice problem with solutions on "," using MathJax notation to write the content"],
        "Step-by-Step Guide":["Create a step-by-step guide with a linebreak between steps explaining "," using MathJax notation to write the content."],
        "Detailed Solution":["Write a detailed step by step solution with a line break between steps on ", " using MathJax notation to write the content."],
        "Explain Concept":["Write a detailed explanation of the conceptual understanding of ", " using MathJax notation to write the content."]
    ]

    let mathKeys = ["5 Multiple Choice", "5 Flashcards", "Practice Problems", "Step-by-Step Guide", "Detailed Solution", "Explain Concept"]

    let scienceDitionary:[String:[String]] = [
        "Vocab List (20 Words)":["Write a 20 word vocab list with definitions beneath the word on "],
        "5 Multiple Choice":["Write five multiple choice questions about "],
        "10 Multiple Choice":["Create ten multiple choice questions that shows answers at the very bottom"],
        "15 Multiple Choice":["Create fifteen original multiple choice questions, each with four options, followed by answers and brief explanations at the bottom, about "],
        "20 Multiple Choice":["Create twenty original multiple choice questions, each with four options, followed by answers and brief explanations at the bottom, about "],
        "5 Flashcards":["Write five flashcards about "],
        "Step-by-Step Guide":["Create a step-by-step guide with a linebreak between steps explaining "],
        "Detailed Solution":["Write a detailed step by step solution with a line break between steps on "],
        "Explain Concept":["Write a detailed explanation of the conceptual understanding of "]
    ]

    let scienceKeys = ["Vocab List (20 Words)", "5 Multiple Choice", "5 Flashcards", "Step-by-Step Guide", "Detailed Solution", "Explain Concept"]

    let historyDitionary:[String:[String]] = [
        "Vocab List (20 Words)":["Write a 20 word vocab list with definitions on "],
        "5 Multiple Choice":["Write five multiple choice questions about "],
        "5 Flashcards":["Write five flashcards about "],
        "10 Multiple Choice":["Create ten multiple choice questions that shows answers at the very bottom"],
        "15 Multiple Choice":["Create fifteen original multiple choice questions, each with four options, followed by answers and brief explanations at the bottom, about "],
        "20 Multiple Choice":["Create twenty original multiple choice questions, each with four options, followed by answers and brief explanations at the bottom, about "],
        "Essay Topics":["Write three comprehensive essay topics on "],
        "Free Response + Essay":["Write a detailed step by step solution with a line break between steps on "],
        "Explain Concept":["Write a detailed explanation of "],
        "Short Essay Examples":["Write two example short free response questions with solutions on "]
    ]

    let historyKeys = ["Vocab List (20 Words)", "5 Multiple Choice", "5 Flashcards", "Essay Topics", "Free Response + Essay", "Explain Concept", "Short Essay Examples"]

    let socialScienceDitionary:[String:[String]] = [
        "Vocab List (20 Words)":["Write a 20 word vocab list with definitions on "],
        "5 Multiple Choice":["Write five multiple choice questions about "],
        "5 Flashcards":["Write five flashcards about "],
        "10 Multiple Choice":["Create ten multiple choice questions that shows answers at the very bottom"],
        "15 Multiple Choice":["Create fifteen original multiple choice questions, each with four options, followed by answers and brief explanations at the bottom, about "],
        "20 Multiple Choice":["Create twenty original multiple choice questions, each with four options, followed by answers and brief explanations at the bottom, about "],
        "Essay Topics":["Write three comprehensive essay topics on "],
        "Free Response + Essay":["Write a detailed step by step solution on "],
        "Explain Concept":["Write a detailed explanation of "],
        "Short Essay Examples":["Write two example short free response questions with solutions on "]
    ]

    let socialScienceKeys = ["Vocab List (20 Words)", "5 Multiple Choice", "5 Flashcards", "Essay Topics", "Short Essay Examples"]

    let englishDitionary:[String:[String]] = [
        "Vocab List (20 Words)":["Write a 20 word vocab list with definitions "],
        "5 Multiple Choice":["Write five multiple choice questions about "],
        "5 Flashcards":["Write five flashcards about ","using semantic HTML details and summary elements, with no JavaScript, CSS, attributes, or remote resources."],
        "Essay Topics":["Write three comprehensive essay topics on "],
        "Free Response + Essay":["Write an example free response question on the example of ", ", and a comprehensive essay that answers all parts of this essay."],
        "Explain Concept":["Write a detailed explanation of "],
        "10 Multiple Choice":["Create ten multiple choice questions that shows answers at the very bottom"],
        "15 Multiple Choice":["Create fifteen original multiple choice questions, each with four options, followed by answers and brief explanations at the bottom, about "],
        "20 Multiple Choice":["Create twenty original multiple choice questions, each with four options, followed by answers and brief explanations at the bottom, about "],
        "Short Essay Examples":["Write two short example free response questions with answers on "],
        "Essay Outline":["Create a Harvard style outline on the topic of "," that includes an introduction with a thesis, outline of multiple body paragraphs with topic sentences, warrants, and evidence. Additionally, a short outline of the conclusion that ties all the points together."]
    ]

    let englishKeys = ["Vocab List (20 Words)", "5 Multiple Choice", "5 Flashcards", "Essay Topics", "Short Essay Examples"]

    /// Prepare the existing format picker without loading views or requesting access.
    @discardableResult
    func configureGenerationFormats() -> Bool {
        if subject == "Math" || field == "Physics" {
            useDictionary = mathDitionary
        } else if subject == "Science" {
            useDictionary = scienceDitionary
        } else if subject == "History" {
            useDictionary = historyDitionary
        } else if subject == "Social Sciences" {
            useDictionary = socialScienceDitionary
        } else if subject == "English" || subject == "Foreign Languages" {
            useDictionary = englishDitionary
        } else {
            useDictionary = [:]
            keys = []
            typeOfQuestion = nil
            questionTypesForDatabse = nil
            return false
        }

        if apCourse != nil {
            useDictionary = [
                "Explain Concept": ["Explain the key idea, connect it to a concrete example, and end with a question that checks understanding of "],
                "Recall Practice": ["Write five original retrieval questions, followed by a separate answer section with reasoning, about "],
                "10 Recall Questions": ["Write ten original retrieval questions, followed by a separate answer section with brief reasoning, about "],
                "15 Recall Questions": ["Write fifteen original retrieval questions, followed by a separate answer section with brief reasoning, about "],
                "20 Recall Questions": ["Write twenty original retrieval questions, followed by a separate answer section with brief reasoning, about "],
                "Free-response Practice": ["Write two original short free-response practice prompts, followed by worked explanations and a self-check list, about "]
            ]
        }
        let preferredOrder = ["10 Recall Questions", "15 Recall Questions", "20 Recall Questions", "Explain Concept", "Recall Practice", "Free-response Practice", "5 Flashcards", "5 Multiple Choice", "10 Multiple Choice", "15 Multiple Choice", "20 Multiple Choice", "Practice Problems", "Step-by-Step Guide", "Detailed Solution", "Vocab List (20 Words)", "Essay Topics", "Essay Outline", "Free Response + Essay", "Short Essay Examples"]
        keys = preferredOrder.filter { useDictionary[$0] != nil }
        keys += useDictionary.keys.filter { !keys.contains($0) }.sorted()
        questionTypesForDatabse = keys.first
        typeOfQuestion = keys.first.flatMap { useDictionary[$0] }
        return true
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        updateGenerationModeLabels()
        AIcademyTheme.applyBackground(to: view)
        view.backgroundColor = .clear
        scrollView.backgroundColor = .clear
        contentView.backgroundColor = .clear
        
        if subject == nil || field == nil || uiColor == nil {
            let cancel = UIAlertAction(title: "OK", style: .cancel){ (action) in
                self.navigationController?.popViewController(animated: true)
            }
            
            let ac1 = UIAlertController(title: "Error", message: "There was an error getting your data..", preferredStyle: .alert)
            ac1.addAction(cancel)
            self.present(ac1, animated: true)
            return
        }
        
        guard configureGenerationFormats() else {
            let cancel = UIAlertAction(title: "OK", style: .cancel){ (action) in
                self.navigationController?.popViewController(animated: true)
            }
            
            let ac1 = UIAlertController(title: "Error", message: "There was an error getting your data..", preferredStyle: .alert)
            ac1.addAction(cancel)
            self.present(ac1, animated: true)
            return
        }
        
        collectionView.dataSource = self
        collectionView.delegate = self
        
        UserService.delegate = self
        self.setupInterface()
        textField.text = initialTopic
        textFieldDidChange(textField)
        if let first = keys.first {
            typeOfQuestion = useDictionary[first]
            questionTypesForDatabse = first
            collectionView.selectItem(at: IndexPath(item: 0, section: 0), animated: false, scrollPosition: [])
        }
        refreshAccessButton()
    }
    
    func createHTML(content: String) {
        let webView = StudyContentWebView(content: content, format: .html)
        webView.onHeightChange = { [weak self] height in
            self?.stackViewHgt.constant = height + 75
        }
        textStackView.addArrangedSubview(webView)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {

        
        webView.evaluateJavaScript("document.readyState", completionHandler: { (complete, error) in
            if complete != nil {
                
                webView.evaluateJavaScript("document.documentElement.scrollHeight") { (height, error) in
                    if let err = error {
                        self.stackViewHgt.constant =  350
                    }
                    else {
                        guard let heightCGFloat = height as? CGFloat
                        else {
                            self.stackViewHgt.constant =  350
                            return
                        }
                        if self.question.contains("MathJax") {
                            self.stackViewHgt.constant =  heightCGFloat/2.5

                        }
                        else {
                            self.stackViewHgt.constant =  heightCGFloat

                            }
                        }
                    }
                }
            })
        }
    
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        // get a reference to our storyboard cell
        guard let cell = self.collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath) as? QuestionTypesCollectionViewCell else {
            return UICollectionViewCell()
        }

        cell.label.text = keys[indexPath.row]
        cell.label.textColor = AIcademyTheme.ink
        cell.label.font = .systemFont(ofSize: 16, weight: .heavy)
        cell.info.text = field
        cell.info.textColor = AIcademyTheme.ink.withAlphaComponent(0.62)
        cell.info.font = .systemFont(ofSize: 12, weight: .medium)

        //cell.layer.cornerRadius = (cell.frame.height)/12
        cell.layer.masksToBounds = true
        cell.layer.cornerRadius = 24
        cell.backgroundColor = AIcademyTheme.surface
        
        cell.layer.borderColor = uiColor?.cgColor
        cell.layer.borderWidth = 1
        cell.layer.shadowColor = AIcademyTheme.ink.cgColor
        cell.layer.shadowOpacity = 0.08
        cell.layer.shadowRadius = 12
        cell.layer.shadowOffset = CGSize(width: 0, height: 8)
        
        let view = UIView()
        //view.layer.cornerRadius = (cell.frame.height)/12
        
        switch subject {
    
        case "Math":

            view.backgroundColor = uiColor?.adjustBrightness(by: 65).withAlphaComponent(0.5)
            cell.selectedBackgroundView = view

        case "Science":
            view.backgroundColor = uiColor?.adjustBrightness(by: 50).withAlphaComponent(0.65)
            cell.selectedBackgroundView = view

        case "Foreign Languages":
                        
            view.backgroundColor  = uiColor?.adjustBrightness(by: 50).withAlphaComponent(0.5)
            cell.selectedBackgroundView = view

        case "Social Sciences":
                        
            view.backgroundColor = uiColor?.adjustBrightness(by: 50).withAlphaComponent(0.5)
            cell.selectedBackgroundView = view

        case "English":
            
            view.backgroundColor = uiColor?.adjustBrightness(by: 100).withAlphaComponent(0.4)
            cell.selectedBackgroundView = view

        case "History":
            view.backgroundColor = uiColor?.adjustBrightness(by: 50).withAlphaComponent(0.5)
            cell.selectedBackgroundView = view
            
        default:
            break
        }

        return cell
    }
    
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return keys.count
    }
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard !isGenerating, keys.indices.contains(indexPath.row) else { return }
        typeOfQuestion = useDictionary[keys[indexPath.row]]
        questionTypesForDatabse = keys[indexPath.row]
        collectionView.accessibilityValue = questionTypesForDatabse
    }
    
    @objc func keyboardWillShow(notification:NSNotification) {

        guard let userInfo = notification.userInfo else { return }
        guard let keyboardValue = userInfo[UIResponder.keyboardFrameBeginUserInfoKey] as? NSValue else { return }
        var keyboardFrame: CGRect = keyboardValue.cgRectValue
        keyboardFrame = self.view.convert(keyboardFrame, from: nil)

        var contentInset:UIEdgeInsets = self.scrollView.contentInset
        contentInset.bottom = keyboardFrame.size.height + 40
        scrollView.contentInset = contentInset
    }

    @objc func keyboardWillHide(notification:NSNotification) {
        let contentInset:UIEdgeInsets = UIEdgeInsets.zero
        scrollView.contentInset = contentInset
    }
    
    func createTextField(content:String){
        let textView = UITextView(frame: .zero, textContainer: nil)

        textView.font = .systemFont(ofSize: 18)
        textView.delegate = self
        textView.text = content
        Utilities.styleTextView(textView, color: uiColor)

        textView.frame = CGRect(x: 0, y: 0, width: self.view.frame.width, height: self.textStackView.frame.height)
        
        self.adjustUITextViewHeight(arg: textView)
        self.stackViewHgt.constant =  textView.frame.height + 25
        self.setDoneOnKeyboard(textView: textView)
        
        self.textStackView.addArrangedSubview(textView)
    }

    func generationBudget() -> Int {
        let baseline = generationMode.outputBudget
        switch questionTypesForDatabse ?? "" {
        case "15 Multiple Choice", "15 Recall Questions": return max(baseline, 6_000)
        case "20 Multiple Choice", "20 Recall Questions": return 8_000
        default: return baseline
        }
    }

    func makeCallToOpenAI(str: String, system: String) {
        guard !isGenerating else { return }
        guard let requestedUserID = Auth.auth().currentUser?.uid else { presentGenerationError(StudyAIRequestError.signInRequired); return }
        setGenerating(true)
        let retryBudget = generationBudget()
        do {
            if try MessageService.hasPendingRequest(endpoint: "getData", data: LegacyAIRequest.generationPayload(message: str, system: system, maxTokens: retryBudget)) {
                executeOpenAICall(str: str, system: system, maxTokens: retryBudget)
                return
            }
        } catch { setGenerating(false); presentGenerationError(error); return }
        StudyAccessManager.shared.accessSnapshot(for: .generator) { snapshot in
            DispatchQueue.main.async {
                guard Auth.auth().currentUser?.uid == requestedUserID else { self.setGenerating(false); return }
                if let message = snapshot.errorMessage {
                    self.setGenerating(false)
                    self.presentGenerationError(NSError(domain: "StudyAccess", code: 1, userInfo: [NSLocalizedDescriptionKey: message]))
                    return
                }
                guard snapshot.canUseFeature else {
                    self.setGenerating(false)
                    self.presentUsageLimitAlert(
                        title: "Daily Study Limit Reached", message: snapshot.limitMessage
                    )
                    return
                }
                let maxTokens = self.generationBudget()
                let modelName = AppConfig.aiModelDisplayName
                let alert = UIAlertController(title: "Create Study Material", message: snapshot.confirmMessage(for: modelName), preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in self.setGenerating(false) })
                alert.addAction(UIAlertAction(title: "Generate", style: .default) { _ in
                    guard Auth.auth().currentUser?.uid == requestedUserID else { self.setGenerating(false); return }
                    self.executeOpenAICall(str: str, system: system, maxTokens: maxTokens)
                })
                self.present(alert, animated: true)
            }
        }
    }

    private func setGenerating(_ generating: Bool) {
        isGenerating = generating
        button.isEnabled = !generating
        collectionView.isUserInteractionEnabled = !generating
        textField.isEnabled = !generating
        toggleGPTType.isEnabled = !generating
    }

    func executeOpenAICall(str: String, system: String, maxTokens: Int) {
        guard let userID = Auth.auth().currentUser?.uid else {
            setGenerating(false)
            presentGenerationError(StudyAIRequestError.signInRequired)
            return
        }
        let topic = textField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let questionType = [apCourse?.title, questionTypesForDatabse].compactMap { $0 }.joined(separator: " · ")
        let data: [String: Any] = LegacyAIRequest.generationPayload(message: str, system: system, maxTokens: maxTokens)
        let indicator = Indicator()
        indicator.alert.title = "Creating your study material..."
        MessageService.requestContent(endpoint: "getData", data: data, onAuthorized: { indicator.showIndicator() }) { [weak self] result in
            self?.setGenerating(false)
            guard let self, Auth.auth().currentUser?.uid == userID else {
                indicator.hideIndicator(completion: nil)
                return
            }
            self.setGenerating(false)
            switch result {
            case .failure(let error):
                indicator.hideIndicator {
                    self.presentGenerationError(error, newRequest: {
                        guard Auth.auth().currentUser?.uid == userID else { return }
                        do {
                            try MessageService.startNewRequest(endpoint: "getData", data: data)
                            self.setGenerating(true)
                            self.executeOpenAICall(str: str, system: system, maxTokens: maxTokens)
                        } catch { self.presentGenerationError(error) }
                    })
                }
            case .success(let content):
                self.generatedContent = content
                self.textStackView.arrangedSubviews.forEach { view in
                    self.textStackView.removeArrangedSubview(view)
                    view.removeFromSuperview()
                }
                self.textStackView.isHidden = false
                self.stackViewHgt.constant = 350
                let documentType: String
                if self.apCourse != nil {
                    documentType = "txt"
                    self.createTextField(content: content)
                } else if str.contains("Write five multiple choice questions about") || str.contains("flashcards") {
                    documentType = "html"
                    self.createHTML(content: content)
                } else if str.contains("MathJax") {
                    documentType = "Latex"
                    self.createRichTextView(content: content)
                } else {
                    documentType = "txt"
                    self.createTextField(content: content)
                }
                DocumentService.putDocument(subject: self.subject ?? "", field: self.field ?? "", text: content, question: str, docType: documentType, questionType: questionType, questionTopic: topic, indicator: indicator) { [weak self] saved in
                    guard !saved, Auth.auth().currentUser?.uid == userID else { return }
                    self?.showSaveError()
                }
                StudyAccessManager.shared.recordSuccessfulUse(for: .generator, expectedUserID: userID) { _ in
                    guard Auth.auth().currentUser?.uid == userID else { return }
                    self.refreshAccessButton()
                }
            }
        }
    }

    private func presentGenerationError(_ error: Error, newRequest: (() -> Void)? = nil) {
        let message = StudyAIErrorMessage.message(for: error) ?? ((error is StudyAIRequestError || (error as NSError).domain == "StudyAccess") ? error.localizedDescription : "We couldn't create your study material. Check your connection and try again. Your topic is still here.")
        let alert = UIAlertController(title: "Couldn't Generate", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .cancel))
        if let newRequest { alert.addAction(UIAlertAction(title: "Start new request · another session", style: .default) { _ in newRequest() }) }
        present(alert, animated: true)
    }

    private func showSaveError() {
        let alert = UIAlertController(title: "Cloud Save Not Confirmed", message: "Your material is still here, and a queued save may sync when you reconnect. Copy any text you want to keep before leaving.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    func createRichTextView(content: String) {
        let webView = StudyContentWebView(content: content, format: .formulaText)
        webView.onHeightChange = { [weak self] height in
            self?.stackViewHgt.constant = height + 75
        }
        webView.layer.cornerRadius = 24
        webView.layer.borderWidth = 2
        webView.layer.borderColor = (uiColor ?? AIcademyTheme.border).cgColor
        webView.clipsToBounds = true
        textStackView.addArrangedSubview(webView)
    }

    func setDoneOnKeyboard(textView:UITextView) {
        let keyboardToolbar = UIToolbar()
        keyboardToolbar.sizeToFit()
        let flexBarButton = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let doneBarButton = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(dismissKeyboard))
        keyboardToolbar.items = [flexBarButton, doneBarButton]
        textView.inputAccessoryView = keyboardToolbar
    }

    @objc func dismissKeyboard() {
        view.endEditing(true)
    }
    
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
    
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        return true;
    }
    func textFieldDidEndEditing(_ textField: UITextField) {
        textFieldDidChange(textField)
    }

    func textFieldDidBeginEditing(_ textField: UITextField) {
        activeTextField = textField
    }
    
    func textViewDidBeginEditing(_ textView: UITextView) {
        activeTextView = textView
    }
    
    @objc private func textFieldDidChange(_ textField: UITextField) {
        let topic = textField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        canSubmit = !topic.isEmpty && topic.count <= topicCharacterLimit
        numberOfCharacters.text = "\(topic.count) / \(topicCharacterLimit) characters"
        numberOfCharacters.textColor = topic.count > topicCharacterLimit ? .systemRed : AIcademyTheme.ink.withAlphaComponent(0.7)
    }

    @IBAction func toggleGPTLevel(_ sender: Any) {
        generationMode = generationMode == .fast ? .deep : .fast
    }

    func textViewDidEndEditing(_ textView: UITextView) {
        activeTextView = nil
    }
    
    
    @IBAction func buttonOnTap(_ sender: Any) {
        guard !isGenerating else { return }
        view.endEditing(true)
        textFieldDidChange(textField)

        if typeOfQuestion != nil {
            if canSubmit {
                var str = ""
                
                let currentField = field ?? ""
                let currentSubject = subject ?? ""
                let questions = typeOfQuestion ?? []

                switch questions.count {
                case 0:
                    str = "On the topic of \(currentField): \(textField.text ?? "")"
                    question = str
                    systemString = " "

                    if currentSubject == "Math" || currentField == "Physics" {
                        systemString = " for inline formulas you use either a dollar sign $. To end the inline math, you have another dollar sign. Don't write the word MathJax in the solution"
                    }

                case 1:
                    if questions[0].contains("Write five multiple choice questions about ") {
                        systemString = mcString
                    } else if questions[0].contains("Write five flashcards about ") {
                        systemString = flashcardString
                    } else if currentSubject == "Math" || currentField == "Physics" {
                        systemString = " for inline formulas you use either a dollar sign $. To end the inline math, you have another dollar sign. Don't write the word MathJax in the solution"
                    } else {
                        systemString = " "
                    }
                    str = "On the topic of \(currentField): \(questions[0]) \(textField.text ?? "")"
                    question = str

                case 2:
                    str = "On the topic of \(currentField): \(questions[0]) \(textField.text ?? "") \(questions[1])"
                    question = str
                    systemString = " "
                    if currentSubject == "Math" || currentField == "Physics" {
                        systemString = " for inline formulas you use either a dollar sign $. To end the inline math, you have another dollar sign. Don't write the word MathJax in the solution"
                    }

                default:
                    str = "On the topic of \(currentField): \(textField.text ?? "")"
                    question = str
                    systemString = " "
                }
                
                if let course = apCourse {
                    systemString = course.generatorContext + " Use readable plain text with Unicode math symbols when needed, no HTML or LaTeX. Separate questions from answers. Never claim these are official exam questions or assign an official exam score."
                    str = "For \(course.title): " + str
                    question = str
                }
                makeCallToOpenAI(str: str, system: systemString)

        }
            else {
                let cancel = UIAlertAction(title: "cancel", style: .cancel){ (action) in
                }
                
                let ac1 = UIAlertController(title: "Error", message: "Enter a topic between 1 and \(topicCharacterLimit) characters.", preferredStyle: .alert)
                ac1.addAction(cancel)
                self.present(ac1, animated: true)
                return
            }
        }
        
        else {
            let cancel = UIAlertAction(title: "cancel", style: .cancel){ (action) in
            }
            
            let ac1 = UIAlertController(title: "Error", message: "Please select a type of question.", preferredStyle: .alert)
            ac1.addAction(cancel)
            self.present(ac1, animated: true)
            return
        }
    }
    
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        let destination = (segue.destination as? UINavigationController)?.topViewController ?? segue.destination
        if let chat = destination as? AskQuestionsViewController {
            chat.studyMaterial = generatedContent
            chat.studyTopic = textField.text ?? field ?? ""
        }
        if segue.identifier == "toPaywallVC" {
            guard let viewcontroller = segue.destination as? PayWallViewController else { return }
            viewcontroller.segueID = "unwindToMain"
        }
    }

    
    func heightForView(text:String, font:UIFont, width:CGFloat) -> CGFloat{
       let label:UILabel = UILabel(frame: CGRectMake(0, 0, width, CGFloat.greatestFiniteMagnitude))
       label.numberOfLines = 0
       label.lineBreakMode = NSLineBreakMode.byWordWrapping
       label.font = font
       label.text = text

       label.sizeToFit()
       return label.frame.height + 50
   }
    func adjustUITextViewHeight(arg : UITextView) {
        arg.translatesAutoresizingMaskIntoConstraints = true
        arg.isScrollEnabled = false
        arg.sizeToFit()
    }
    @IBAction func tokensOnTap(_ sender: Any) {
        performSegue(withIdentifier: "toPaywallVC", sender: self)
    }
    
    @IBAction func unwindToMain(segue: UIStoryboardSegue){
        refreshAccessButton()
        }
    
    func setupInterface() {
        // Reuse storyboard controls/actions, but replace its fixed frames and
        // floating controls with one readable, self-sizing scroll layout.
        let formatPicker = collectionView!
        formatPicker.accessibilityIdentifier = "generator.formats"
        formatPicker.accessibilityValue = questionTypesForDatabse
        let topicInput = textField!
        let counter = numberOfCharacters!
        let results = textStackView!
        let createButton = button!
        let planButton = tokensButton!
        let followUpButton = chatButton!
        let infoButton = helpButton!
        let controls: [UIView] = [formatPicker, topicInput, counter, results, createButton, planButton, followUpButton, infoButton]
        controls.forEach { control in
            control.removeFromSuperview()
            control.constraints.filter { $0.firstAttribute == .height || $0.firstAttribute == .width }
                .forEach { $0.isActive = false }
            control.translatesAutoresizingMaskIntoConstraints = false
        }
        view.subviews.forEach { $0.removeFromSuperview() }
        view.backgroundColor = AIcademyTheme.softSurface

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.keyboardDismissMode = .interactive
        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 20
        view.addSubview(scroll)
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -28),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        ])
        scrollView = scroll
        contentView = stack
        stackView = stack
        installHeroIfNeeded()

        let formatTitle = UILabel()
        formatTitle.text = "Choose your format"
        formatTitle.font = .preferredFont(forTextStyle: .headline)
        formatTitle.textColor = AIcademyTheme.ink
        formatTitle.adjustsFontForContentSizeCategory = true
        var planStyle = UIButton.Configuration.tinted()
        planStyle.baseForegroundColor = AIcademyTheme.cyan
        planStyle.baseBackgroundColor = AIcademyTheme.cyan
        planStyle.cornerStyle = .capsule
        planStyle.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .preferredFont(forTextStyle: .caption1)
            return outgoing
        }
        planButton.configuration = planStyle
        let formatHeader = UIStackView(arrangedSubviews: [formatTitle, planButton])
        formatHeader.spacing = 12
        formatHeader.alignment = .center
        formatTitle.setContentHuggingPriority(.defaultLow, for: .horizontal)
        planButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        stack.addArrangedSubview(formatHeader)
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 170, height: 82)
        layout.minimumLineSpacing = 12
        formatPicker.setCollectionViewLayout(layout, animated: false)
        formatPicker.backgroundColor = .clear
        formatPicker.showsHorizontalScrollIndicator = true
        formatPicker.heightAnchor.constraint(equalToConstant: 94).isActive = true
        stack.addArrangedSubview(formatPicker)

        let topicTitle = UILabel()
        topicTitle.text = "What are we exploring?"
        topicTitle.font = .preferredFont(forTextStyle: .headline)
        topicTitle.adjustsFontForContentSizeCategory = true
        topicTitle.textColor = AIcademyTheme.ink
        stack.addArrangedSubview(topicTitle)
        topicInput.addTarget(self, action: #selector(textFieldDidChange(_:)), for: .editingChanged)
        topicInput.delegate = self
        topicInput.font = .preferredFont(forTextStyle: .body)
        topicInput.adjustsFontForContentSizeCategory = true
        topicInput.textColor = AIcademyTheme.ink
        topicInput.backgroundColor = .white
        topicInput.borderStyle = .none
        topicInput.layer.cornerRadius = 16
        topicInput.layer.borderWidth = 1
        topicInput.layer.borderColor = AIcademyTheme.border.cgColor
        topicInput.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        topicInput.leftViewMode = .always
        topicInput.placeholder = "Enter a topic or concept"
        topicInput.returnKeyType = .done
        topicInput.heightAnchor.constraint(greaterThanOrEqualToConstant: 54).isActive = true
        stack.addArrangedSubview(topicInput)

        counter.font = .preferredFont(forTextStyle: .caption1)
        counter.textColor = AIcademyTheme.ink.withAlphaComponent(0.65)
        var helpStyle = UIButton.Configuration.plain()
        helpStyle.image = UIImage(systemName: "questionmark.circle")
        helpStyle.baseForegroundColor = AIcademyTheme.cyan
        infoButton.configuration = helpStyle
        infoButton.accessibilityLabel = "Help with study material"
        infoButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
        infoButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
        let details = UIStackView(arrangedSubviews: [counter, infoButton])
        details.alignment = .center
        stack.addArrangedSubview(details)
        stack.setCustomSpacing(6, after: topicInput)

        var createStyle = UIButton.Configuration.filled()
        createStyle.title = "Create study material"
        createStyle.image = UIImage(systemName: "sparkles")
        createStyle.imagePadding = 10
        createStyle.baseBackgroundColor = AIcademyTheme.cyan
        createStyle.baseForegroundColor = .white
        createStyle.cornerStyle = .large
        createStyle.contentInsets = NSDirectionalEdgeInsets(top: 17, leading: 18, bottom: 17, trailing: 18)
        createButton.configuration = createStyle
        createButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 54).isActive = true
        stack.addArrangedSubview(createButton)

        results.isHidden = true
        results.axis = .vertical
        results.spacing = 12
        stack.addArrangedSubview(results)
        let resultHeight = results.heightAnchor.constraint(equalToConstant: 0)
        resultHeight.isActive = true
        stackViewHgt = resultHeight
        var chatStyle = UIButton.Configuration.tinted()
        chatStyle.title = "Ask Carlisle"
        chatStyle.image = UIImage(systemName: "bubble.left.and.bubble.right")
        chatStyle.imagePadding = 10
        chatStyle.baseForegroundColor = AIcademyTheme.cyan
        chatStyle.cornerStyle = .large
        chatStyle.contentInsets = NSDirectionalEdgeInsets(top: 15, leading: 16, bottom: 15, trailing: 16)
        // Clear the storyboard's full-size mascot state image before applying a symbol.
        followUpButton.setImage(UIImage(systemName: "bubble.left.and.bubble.right"), for: .normal)
        followUpButton.setTitle("Ask Carlisle", for: .normal)
        chatStyle.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 20)
        chatStyle.baseBackgroundColor = AIcademyTheme.cyan
        followUpButton.configuration = chatStyle
        followUpButton.imageView?.contentMode = .scaleAspectFit
        followUpButton.heightAnchor.constraint(equalToConstant: 54).isActive = true
        stack.addArrangedSubview(followUpButton)

        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow), name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillHide), name: UIResponder.keyboardWillHideNotification, object: nil)
        refreshAccessButton()
    }

    private func refreshAccessButton() {
        StudyAccessManager.shared.accessSnapshot(for: .generator) { snapshot in
            DispatchQueue.main.async {
                self.tokensButton.setTitle(snapshot.buttonTitle, for: .normal)
            }
        }
    }

    private func presentUsageLimitAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Not Now", style: .cancel))
        alert.addAction(UIAlertAction(title: "Go Premium", style: .default) { _ in
            self.performSegue(withIdentifier: "toPaywallVC", sender: self)
        })
        present(alert, animated: true)
    }

    private func installHeroIfNeeded() {
        guard stackView.arrangedSubviews.first(where: { $0.tag == heroTag }) == nil else { return }

        let heroCard = UIView()
        heroCard.tag = heroTag
        heroCard.backgroundColor = UIColor(red: 0.93, green: 0.90, blue: 1, alpha: 1)
        heroCard.layer.cornerRadius = 24

        let heroImage = UIImageView(frame: .zero)
        heroImage.image = UIImage(named: "Carlisle")
        heroImage.contentMode = .scaleAspectFit
        heroImage.translatesAutoresizingMaskIntoConstraints = false

        let title = UILabel()
        title.translatesAutoresizingMaskIntoConstraints = false
        title.numberOfLines = 0
        title.text = "Your next study win"
        AIcademyTheme.styleTitle(title, size: 24)

        let subtitle = UILabel()
        subtitle.translatesAutoresizingMaskIntoConstraints = false
        subtitle.numberOfLines = 0
        subtitle.text = apCourse == nil ? "Choose how you want to practice. Carlisle will take it from here." : "Original AP practice. Explain your reasoning, then check your understanding."
        AIcademyTheme.styleSubtitle(subtitle, size: 15)

        let pill = UILabel()
        pill.translatesAutoresizingMaskIntoConstraints = false
        generationModePill = pill
        updateGenerationModeLabels()
        pill.font = .systemFont(ofSize: 12, weight: .bold)
        pill.textColor = AIcademyTheme.ink
        pill.backgroundColor = (uiColor ?? AIcademyTheme.yellow).withAlphaComponent(0.2)
        pill.layer.cornerRadius = 14
        pill.clipsToBounds = true

        let textStack = UIStackView(arrangedSubviews: [pill, title, subtitle])
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.axis = .vertical
        textStack.spacing = 10
        textStack.alignment = .leading

        heroCard.addSubview(heroImage)
        heroCard.addSubview(textStack)

        NSLayoutConstraint.activate([
            heroImage.leadingAnchor.constraint(equalTo: heroCard.leadingAnchor, constant: 18),
            heroImage.topAnchor.constraint(equalTo: heroCard.topAnchor, constant: 18),
            heroImage.widthAnchor.constraint(equalToConstant: 64),
            heroImage.heightAnchor.constraint(equalToConstant: 64),

            textStack.leadingAnchor.constraint(equalTo: heroImage.trailingAnchor, constant: 16),
            textStack.trailingAnchor.constraint(equalTo: heroCard.trailingAnchor, constant: -18),
            textStack.topAnchor.constraint(equalTo: heroCard.topAnchor, constant: 18),
            textStack.bottomAnchor.constraint(equalTo: heroCard.bottomAnchor, constant: -18),

            heroCard.heightAnchor.constraint(greaterThanOrEqualToConstant: 124)
        ])

        stackView.insertArrangedSubview(heroCard, at: 0)
    }

    private func installResultsCardIfNeeded() {
        guard textStackView.arrangedSubviews.first(where: { $0.tag == resultsCardTag }) == nil else { return }

        let header = UIView()
        header.tag = resultsCardTag
        header.translatesAutoresizingMaskIntoConstraints = false
        header.backgroundColor = AIcademyTheme.surface.withAlphaComponent(0.95)
        header.layer.cornerRadius = 22
        header.layer.borderWidth = 2
        header.layer.borderColor = (uiColor ?? AIcademyTheme.border).cgColor

        let title = UILabel()
        title.translatesAutoresizingMaskIntoConstraints = false
        title.text = "Generated Study Sheet"
        AIcademyTheme.styleTitle(title, size: 22)

        let subtitle = UILabel()
        subtitle.translatesAutoresizingMaskIntoConstraints = false
        subtitle.text = "Your generated material will appear here once Carlisle finishes."
        subtitle.numberOfLines = 0
        AIcademyTheme.styleSubtitle(subtitle, size: 14)

        header.addSubview(title)
        header.addSubview(subtitle)
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 18),
            title.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -18),
            title.topAnchor.constraint(equalTo: header.topAnchor, constant: 16),
            subtitle.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 18),
            subtitle.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -18),
            subtitle.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            subtitle.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -16)
        ])

        textStackView.insertArrangedSubview(header, at: 0)
    }
    
    @IBAction func helpButtonOnTap(_ sender: Any) {
        performSegue(withIdentifier: "toHelp", sender: self)
    }
    
    func showActivityIndicator() {
        activityView = UIActivityIndicatorView(style: .large)
        activityView?.center = self.view.center
        self.view.addSubview(activityView!)
        activityView?.startAnimating()
    }

    func hideActivityIndicator(){
        if (activityView != nil){
            activityView?.stopAnimating()
        }
    }
    
    @IBAction func chatButtonOnPress(_ sender: Any) {
        performSegue(withIdentifier: "toChat", sender: self)
    }
    
    
}
