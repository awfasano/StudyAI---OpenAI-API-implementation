import Foundation
import FirebaseFirestore
import FirebaseAuth
import UIKit

let DocumentService = _DocumentService()

protocol reloadDelegate: AnyObject {
    func reload(success: Bool)
}

protocol alertDelegate: AnyObject {
    func showAlertDel(success: Bool)
}

final class _DocumentService {
    let db = Firestore.firestore()

    var updated = false
    private static let emptyFields: [String: [String: [docInfo]]] = [
        "Math": ["Algebra": [], "Geometry": [], "Trigonometry": [], "Calculus": [], "Statistics and Probability": []],
        "Science": ["Biology": [], "Chemistry": [], "Physics": [], "Earth Science": [], "Environmental Science": []],
        "Social Sciences": ["Macroeconomics": [], "Microeconomics": [], "Psychology": [], "Government": [], "Geography": []],
        "History": ["US History": [], "European History": [], "World History": [], "Art History": []],
        "English": ["Poetry": [], "Essays": [], "Grammar": []],
        "Foreign Languages": ["Spanish": [], "French": [], "Japanese": [], "Chinese": [], "German": [], "Korean": []]
    ]

    var fields = emptyFields
    var keysFields = ["Math", "Science", "Social Sciences", "History", "English", "Foreign Languages"]
    weak var delegate: reloadDelegate?
    var listener: ListenerRegistration?
    private var listeningUserID: String?
    private var listenerGeneration = UUID()
    private var loadingIndicator: Indicator?

    // Firestore manages connection suspension itself. Removing the listener in the
    // background without reattaching it left history frozen after returning to the app.
    func movedTobackground() {}

    func reset() {
        listenerGeneration = UUID()
        loadingIndicator?.hideIndicator(completion: nil)
        loadingIndicator = nil
        listener?.remove()
        listener = nil
        listeningUserID = nil
        fields = Self.emptyFields
        updated = false
    }

    func getData() {
        guard let userID = Auth.auth().currentUser?.uid else {
            reset()
            delegate?.reload(success: false)
            return
        }
        if listeningUserID == userID, listener != nil {
            if updated { delegate?.reload(success: true) }
            return
        }
        reset()
        listeningUserID = userID
        let generation = listenerGeneration
        let indicator = Indicator()
        loadingIndicator = indicator
        indicator.showIndicator()

        listener = db.collection("users").document(userID).collection("Past Questions").addSnapshotListener { [weak self] snapshot, error in
            guard let self, Auth.auth().currentUser?.uid == userID,
                  self.listeningUserID == userID, self.listenerGeneration == generation else {
                indicator.hideIndicator(completion: nil)
                return
            }
            guard error == nil, let snapshot else {
                self.listener?.remove()
                self.listener = nil
                self.updated = false
                indicator.hideIndicator {
                    guard self.listenerGeneration == generation, Auth.auth().currentUser?.uid == userID else { return }
                    self.delegate?.reload(success: false)
                }
                return
            }

            var fields = Self.emptyFields
            for document in snapshot.documents {
                for (key, value) in document.data() {
                    guard let data = value as? [String: Any] else { continue }
                    let entry = docInfo(data: data, key: key, subjecID: document.documentID)
                    guard !entry.field.isEmpty else { continue }
                    if fields[entry.subject] == nil { fields[entry.subject] = [:] }
                    if fields[entry.subject]?[entry.field] == nil { fields[entry.subject]?[entry.field] = [] }
                    fields[entry.subject]?[entry.field]?.append(entry)
                }
            }
            self.fields = fields
            self.updated = true
            indicator.hideIndicator {
                guard self.listenerGeneration == generation, Auth.auth().currentUser?.uid == userID else { return }
                self.delegate?.reload(success: true)
            }
        }
    }

    func deleteDocument(subject: String, docInformation: docInfo) {
        deletePastQuestion(doc: docInformation)
    }

    func putDocument(subject: String, field: String, text: String, question: String?, docType: String, questionType: String, questionTopic: String, indicator: Indicator, completion: ((Bool) -> Void)? = nil) {
        // Let the user read the generated result while Firestore persists it. Offline
        // writes may wait for connectivity; they must not keep a blocking spinner up.
        indicator.hideIndicator(completion: nil)
        guard let userID = Auth.auth().currentUser?.uid,
              LegacyHistoryValidation.isValid(subject: subject, field: field, text: text, question: question ?? "", docType: docType, questionType: questionType, questionTopic: questionTopic) else {
            DispatchQueue.main.async {
                if let completion { completion(false) } else { self.delegate?.reload(success: false) }
            }
            return
        }
        let now = Date()
        let entry: [String: Any] = [
            "question": question ?? "", "text": text, "docType": docType,
            "date": now.getFormattedDate(format: "yyyy-MM-dd HH:mm a"),
            "createdAt": now.timeIntervalSince1970, "field": field,
            "questionType": questionType, "questionTopic": questionTopic
        ]
        let ref = db.collection("users").document(userID).collection("Past Questions").document(subject)
        let callback = StudyCallback<Bool> { confirmed in
            let isCurrentAccount = Auth.auth().currentUser?.uid == userID
            if let completion { completion(isCurrentAccount && confirmed) }
            else if isCurrentAccount { self.delegate?.reload(success: confirmed) }
        }
        // Firestore may queue an offline write indefinitely. A false result means
        // cloud confirmation is unavailable; it does not cancel that queued write.
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { callback.finish(false) }
        ref.setData([UUID().uuidString: entry], merge: true) { error in
            if Auth.auth().currentUser?.uid == userID, self.listener == nil { self.updated = false }
            callback.finish(error == nil)
        }
    }

    func deletePastQuestion(doc: docInfo) {
        guard let userID = Auth.auth().currentUser?.uid,
              LegacyHistoryValidation.isDocumentID(doc.subject), LegacyHistoryValidation.isFieldName(doc.id) else {
            delegate?.reload(success: false)
            return
        }
        let ref = db.collection("users").document(userID).collection("Past Questions").document(doc.subject)
        // Snapshot listeners immediately reflect Firestore's locally queued delete.
        // Offline writes must not put a blocking overlay over the entire app.
        ref.updateData([FieldPath([doc.id]): FieldValue.delete()]) { error in
            guard Auth.auth().currentUser?.uid == userID else { return }
            if error == nil, let index = self.fields[doc.subject]?[doc.field]?.firstIndex(where: { $0.id == doc.id }) {
                self.fields[doc.subject]?[doc.field]?.remove(at: index)
            }
            self.delegate?.reload(success: error == nil)
        }
    }

    func formatNumber(_ n: Int) -> String {
        let num = abs(Double(n))
        let sign = (n < 0) ? "-" : ""

        switch num {
        case 1_000_000_000...:
            var formatted = num / 1_000_000_000
            formatted = formatted.reduceScale(to: 1)
            return "\(sign)\(formatted)B"
        case 1_000_000...:
            var formatted = num / 1_000_000
            formatted = formatted.reduceScale(to: 1)
            return "\(sign)\(formatted)M"
        case 1_000...:
            var formatted = num / 1_000
            formatted = formatted.reduceScale(to: 1)
            return "\(sign)\(formatted)K"
        case 0...:
            return "\(n)"
        default:
            return "\(sign)\(n)"
        }
    }

    func randomString(length: Int) -> String {
        let letters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
        return String((0..<length).map { _ in letters.randomElement()! })
    }
}

/// Bounds one legacy history entry; the subject collection retains its original
/// map schema so recovered saved sets remain readable.
enum LegacyHistoryValidation {
    static func isDocumentID(_ value: String) -> Bool {
        isFieldName(value) && !value.contains("/") && value != "." && value != ".."
    }
    static func isFieldName(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 1_500 && !value.unicodeScalars.contains(where: { $0.value == 0 }) &&
        !(value.hasPrefix("__") && value.hasSuffix("__"))
    }
    static func isValid(subject: String, field: String, text: String, question: String,
                        docType: String, questionType: String, questionTopic: String) -> Bool {
        isDocumentID(subject) && !field.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        ["html", "Latex", "txt"].contains(docType) &&
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text.utf8.count <= 256_000 &&
        question.utf8.count <= 128_000 && field.utf8.count <= 1_000 &&
        questionType.utf8.count <= 1_000 && questionTopic.utf8.count <= 8_000 &&
        [field, text, question, questionType, questionTopic].allSatisfy { value in !value.unicodeScalars.contains(where: { $0.value == 0 }) }
    }
}
