//
//  DocumentViewController.swift
//  StudyAI
//
//  Created by Anthony Fasano on 4/4/23.
//

import UIKit
import WebKit
import PDFKit
import SwiftUI

class DocumentViewController: UIViewController, WKNavigationDelegate,UITextViewDelegate {
    @IBOutlet weak var stackViewHgt: NSLayoutConstraint!
    @IBOutlet weak var textStackView: UIStackView!
    
    var webView:WKWebView?
    var docInformation:docInfo?
    private let headerTag = 8_901
    
    override func viewDidLoad() {
        super.viewDidLoad()
        AIcademyTheme.applyBackground(to: view)
        view.backgroundColor = .clear
        textStackView.spacing = 18
        installHeaderIfNeeded()

        guard let docInfoNotNil = docInformation else {
            let alertController = UIAlertController(title: "Error", message: "Getting your information", preferredStyle: .alert)
            let action = UIAlertAction(title: "Ok", style: .default) { UIAlertAction in
                self.navigationController?.popViewController(animated: true)
            }
            alertController.addAction(action)
            self.present(alertController, animated: true, completion: nil)
            return
        }
        
        if !docInfoNotNil.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let chat = UIBarButtonItem(title: "Ask AI", style: .plain, target: self, action: #selector(askAboutDocument))
            chat.accessibilityIdentifier = "document.chat"
            navigationItem.rightBarButtonItems = (navigationItem.rightBarButtonItems ?? []) + [chat]
        }
        if docInfoNotNil.docType == "sourceStudySet" {
            showImportedStudySet(docInfoNotNil.text)
            return
        }
        switch docInfoNotNil.docType {
        case "html":
            createHTML(content:docInfoNotNil.text)
        case "Latex":
            createRichTextView(content:docInfoNotNil.text)
        case "txt":
            createTextField(content:docInfoNotNil.text)
        default:
            break
        }
        // Do any additional setup after loading the view.
    }
    
    private func showImportedStudySet(_ document: String) {
        let hosted: AnyView
        do {
            let set = try ImportedStudySet.decodeSavedDocument(document)
            hosted = AnyView(ScrollView {
                SourceStudyResultContent(studySet: set)
                    .padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
            }.background(AIcademySwiftUIBackground()).tint(Color(uiColor: AIcademyTheme.cyan)))
        } catch {
            hosted = AnyView(VStack(spacing: 16) {
                Image(systemName: "doc.badge.ellipsis").font(.largeTitle)
                Text("This study set couldn't be opened.").font(.headline)
                Text("Your saved copy is still in My work. Try opening it again after updating the app.").font(.subheadline)
            }.padding(24))
        }
        view.subviews.forEach { $0.removeFromSuperview() }
        let host = UIHostingController(rootView: hosted)
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
    }

    @objc private func askAboutDocument() {
        guard let document = docInformation else { return }
        view.endEditing(true)
        let host = UIHostingController(rootView: MaterialChatView(context: .savedDocument(document), onClose: { [weak self] in
            self?.dismiss(animated: true)
        }))
        present(host, animated: true)
    }

    @IBAction func downloadOnTap(_ sender: Any) {
        guard let docInfoNotNil = docInformation else {
            let alertController = UIAlertController(title: "Error", message: "Getting your information", preferredStyle: .alert)
            let action = UIAlertAction(title: "Ok", style: .default) { UIAlertAction in
                self.navigationController?.popViewController(animated: true)
            }
            alertController.addAction(action)
            self.present(alertController, animated: true, completion: nil)
            return
        }
        
        if docInfoNotNil.docType == "sourceStudySet", let set = try? ImportedStudySet.decodeSavedDocument(docInfoNotNil.text) {
            exportPDFText(fmt: UISimpleTextPrintFormatter(text: set.studyText))
            return
        }
        convertToPdfFileAndShare(str: docInfoNotNil.text, type: docInfoNotNil.docType, docInfoNotNil: docInfoNotNil)
       }

    @objc func download(){

    }
    
    func createHTML(content:String) {
        webView = WKWebView()
        webView?.navigationDelegate = self
        webView?.layer.cornerRadius = 24
        webView?.layer.borderWidth = 2
        webView?.layer.borderColor = AIcademyTheme.border.cgColor
        webView?.clipsToBounds = true
        webView?.loadHTMLString(content, baseURL: nil)
        self.textStackView.addArrangedSubview(webView ?? WKWebView())
    }
    
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {

        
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
                self.stackViewHgt.constant =  heightCGFloat + 75
            }
        }
    }
    
    func createTextField(content:String){
        let textView = UITextView(frame: .zero, textContainer: nil)

        textView.font = .systemFont(ofSize: 18)
        textView.delegate = self
        textView.text = content
        Utilities.styleTextView(textView, color: AIcademyTheme.magenta)

        textView.frame = CGRect(x: 0, y: 0, width: self.view.frame.width, height: self.textStackView.frame.height)
        
        self.adjustUITextViewHeight(arg: textView)
        self.stackViewHgt.constant =  textView.frame.height + 75
        self.setDoneOnKeyboard(textView: textView)
        self.textStackView.addArrangedSubview(textView)
    }
    
    func createRichTextView(content:String){
        webView = WKWebView()
        webView?.navigationDelegate = self
        webView?.layer.cornerRadius = 24
        webView?.layer.borderWidth = 2
        webView?.layer.borderColor = AIcademyTheme.magenta.cgColor
        webView?.clipsToBounds = true

        
        let str = """
        <html>
        <head>
        <title>MathJax TeX Test Page</title>
        <script>
        MathJax = {
          tex: {
            inlineMath: [['$', '$'], ['\\(', '\\)']]
          },
          svg: {
            fontCache: 'global'
          }
        };
        </script>
        <script type="text/javascript" id="MathJax-script" async
          src="https://cdn.jsdelivr.net/npm/mathjax@3/es5/tex-chtml.js">
        </script>
        </head>
        <body>
        <span style=\"font-family: helvetica; font-size: 28">\(content)</span>
        </body>
        </html>
"""
        webView?.loadHTMLString(str, baseURL: nil)
        self.textStackView.addArrangedSubview(webView ?? WKWebView())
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
    
    func convertToPdfFileAndShare(str: String,type:String, docInfoNotNil: docInfo){
        
        switch docInfoNotNil.docType {
        case "html":
            
            exportPDFHTML()
            
        case "Latex":

            let str1 = """
            <html>
            <head>
            <title>MathJax TeX Test Page</title>
            <script>
            MathJax = {
              tex: {
                inlineMath: [['$', '$'], ['\\(', '\\)']]
              },
              svg: {
                fontCache: 'global'
              }
            };
            </script>
            <script type="text/javascript" id="MathJax-script" async
              src="https://cdn.jsdelivr.net/npm/mathjax@3/es5/tex-chtml.js">
            </script>
            </head>
            <body>
            <span style=\"font-family: helvetica; font-size: 20">\(str)</span>
            </body>
            </html>
    """
            
            exportPDFHTML()
            
        case "txt":
            let fmt = UISimpleTextPrintFormatter(text: docInfoNotNil.text)
            exportPDFText(fmt: fmt)
        default:
            break
        }
    }
    
    func exportPDFText(fmt: UISimpleTextPrintFormatter) {
        
        // 2. Assign print formatter to UIPrintPageRenderer
        let render = UIPrintPageRenderer()
        render.addPrintFormatter(fmt, startingAtPageAt: 0)
        
        // 3. Assign paperRect and printableRect
        let page = CGRect(x: 50, y: 50, width: 550, height: 750) // A4, 72 dpi
        render.setValue(page, forKey: "paperRect")
        render.setValue(page, forKey: "printableRect")
        
        // 4. Create PDF context and draw
        let pdfData = NSMutableData()
        UIGraphicsBeginPDFContextToData(pdfData, .zero, nil)
        
        for i in 0..<render.numberOfPages {
            UIGraphicsBeginPDFPage();
            render.drawPage(at: i, in: UIGraphicsGetPDFContextBounds())
        }
        
        UIGraphicsEndPDFContext();
        
        // 5. Save PDF file
        guard let outputURL = try? FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: false).appendingPathComponent("output").appendingPathExtension("pdf")
            else { return }
        
        pdfData.write(to: outputURL, atomically: true)
        
        if FileManager.default.fileExists(atPath: outputURL.path){
            
            let url = URL(fileURLWithPath: outputURL.path)
            let activityViewController: UIActivityViewController = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            activityViewController.popoverPresentationController?.sourceView=self.view
            
            //If user on iPad
            if UIDevice.current.userInterfaceIdiom == .pad {
                if activityViewController.responds(to: #selector(getter: UIViewController.popoverPresentationController)) {
                }
            }
            present(activityViewController, animated: true, completion: nil)
        }
        else {
        }
    }
    
    func exportPDFHTML() {
        // 2. Assign print formatter to UIPrintPageRenderer
        
        let render = UIPrintPageRenderer()
        guard let webViewNotNil = webView else {
            return
        }
        
        render.addPrintFormatter(webViewNotNil.viewPrintFormatter(), startingAtPageAt: 0)
        
        // 3. Assign paperRect and printableRect
        let page = CGRect(x: 50, y: 50, width: 550, height: 750) // A4, 72 dpi
        render.setValue(page, forKey: "paperRect")
        render.setValue(page, forKey: "printableRect")
        
        // 4. Create PDF context and draw
        let pdfData = NSMutableData()
        UIGraphicsBeginPDFContextToData(pdfData, .zero, nil)
        
        for i in 0..<render.numberOfPages {
            UIGraphicsBeginPDFPage();
            render.drawPage(at: i, in: UIGraphicsGetPDFContextBounds())
        }
        
        UIGraphicsEndPDFContext();
        
        // 5. Save PDF file
        guard let outputURL = try? FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: false).appendingPathComponent("\(docInformation?.field ?? "")\(docInformation?.dateString ?? "output")").appendingPathExtension("pdf")
            else { return }
        
        pdfData.write(to: outputURL, atomically: true)
        
        if FileManager.default.fileExists(atPath: outputURL.path){
            
            let url = URL(fileURLWithPath: outputURL.path)
            let activityViewController: UIActivityViewController = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            activityViewController.popoverPresentationController?.sourceView=self.view
            
            //If user on iPad
            if UIDevice.current.userInterfaceIdiom == .pad {
                if activityViewController.responds(to: #selector(getter: UIViewController.popoverPresentationController)) {
                }
            }
            present(activityViewController, animated: true, completion: nil)
        }
        else {
        }
    }

    private func installHeaderIfNeeded() {
        guard textStackView.arrangedSubviews.first(where: { $0.tag == headerTag }) == nil else { return }

        let card = UIView()
        card.tag = headerTag
        AIcademyTheme.styleSurface(card, tint: AIcademyTheme.magenta)
        card.translatesAutoresizingMaskIntoConstraints = false

        let title = UILabel()
        title.translatesAutoresizingMaskIntoConstraints = false
        title.numberOfLines = 0
        title.text = docInformation?.questionTopic ?? "Saved Study Material"
        AIcademyTheme.styleTitle(title, size: 26)

        let subtitle = UILabel()
        subtitle.translatesAutoresizingMaskIntoConstraints = false
        subtitle.numberOfLines = 0
        subtitle.text = "\(docInformation?.questionType ?? "Study sheet") • \(docInformation?.dateString ?? "")"
        AIcademyTheme.styleSubtitle(subtitle, size: 14)

        card.addSubview(title)
        card.addSubview(subtitle)
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            title.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            title.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            subtitle.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            subtitle.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            subtitle.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            subtitle.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18)
        ])

        textStackView.insertArrangedSubview(card, at: 0)
    }
}
