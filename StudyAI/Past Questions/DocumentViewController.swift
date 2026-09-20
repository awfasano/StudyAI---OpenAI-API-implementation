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
    
    func createHTML(content: String) {
        showWebContent(content, format: .html, border: AIcademyTheme.border)
    }

    private func showWebContent(_ content: String, format: StudyContentRenderer.Format, border: UIColor) {
        let renderedView = StudyContentWebView(content: content, format: format)
        renderedView.onHeightChange = { [weak self] height in
            self?.stackViewHgt.constant = height + 75
        }
        renderedView.layer.cornerRadius = 24
        renderedView.layer.borderWidth = 2
        renderedView.layer.borderColor = border.cgColor
        renderedView.clipsToBounds = true
        webView = renderedView
        textStackView.addArrangedSubview(renderedView)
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
    
    func createRichTextView(content: String) {
        showWebContent(content, format: .formulaText, border: AIcademyTheme.magenta)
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
    
    func convertToPdfFileAndShare(str: String, type: String, docInfoNotNil: docInfo) {
        switch docInfoNotNil.docType {
        case "html", "Latex":
            exportPDFHTML()
        case "txt":
            exportPDFText(fmt: UISimpleTextPrintFormatter(text: docInfoNotNil.text))
        default:
            showExportError("This document format cannot be exported right now.")
        }
    }

    func exportPDFText(fmt: UISimpleTextPrintFormatter) {
        exportPDF(using: fmt)
    }

    func exportPDFHTML() {
        guard let document = docInformation else { return }
        if document.docType == "Latex", let webView = webView as? StudyContentWebView {
            guard !webView.isLoading, webView.isReadyForExport else {
                showExportError("Your document is still loading. Try exporting it again in a moment.")
                return
            }
            // Only the isolated renderer's view may be printed. Its model-supplied
            // content was escaped before the pinned formula library processed it.
            exportPDF(using: webView.viewPrintFormatter())
        } else {
            // Rebuild an immutable sanitized copy. Expanding details into sections
            // ensures every flashcard answer is included, even if closed onscreen.
            let html = StudyContentRenderer.htmlDocument(content: document.text, format: .html, forPrint: true)
            exportPDF(using: UIMarkupTextPrintFormatter(markupText: html))
        }
    }

    private func exportPDF(using formatter: UIPrintFormatter) {
        guard presentedViewController == nil else { return }
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
        let paper = CGRect(x: 0, y: 0, width: 612, height: 792)
        renderer.setValue(paper, forKey: "paperRect")
        renderer.setValue(paper.insetBy(dx: 36, dy: 36), forKey: "printableRect")
        let pageCount = renderer.numberOfPages
        guard pageCount > 0 else {
            showExportError("No pages were ready to export. Try again after the document finishes loading.")
            return
        }
        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, paper, nil)
        for page in 0..<pageCount {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: page, in: paper)
        }
        UIGraphicsEndPDFContext()
        // Never use generated content or remote metadata in filesystem paths.
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("StudyAI-\(UUID().uuidString).pdf")
        do {
            try (data as Data).write(to: outputURL, options: .atomic)
        } catch {
            showExportError("Your PDF couldn't be saved. " + error.localizedDescription)
            return
        }
        let activity = UIActivityViewController(activityItems: [outputURL], applicationActivities: nil)
        activity.popoverPresentationController?.sourceView = view
        activity.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        activity.completionWithItemsHandler = { _, _, _, _ in
            try? FileManager.default.removeItem(at: outputURL)
        }
        present(activity, animated: true)
    }

    private func showExportError(_ message: String) {
        let alert = UIAlertController(title: "Unable to Export PDF", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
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
