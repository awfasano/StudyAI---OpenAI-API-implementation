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
    var db: Firestore { Firestore.firestore() }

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
    private var historyListener: ListenerRegistration?
    private var individualEntries: [String: docInfo] = [:]
    private var legacyEntries: [docInfo] = []
    private var lastHistoryDocument: DocumentSnapshot?
    private var scope: (subject: String, field: String)?
    private(set) var hasMoreHistory = false
    private(set) var isLoadingHistory = false
    private var legacyLoaded = false
    private var historyLoaded = false
    private var loadedOlderHistory = false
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
        historyListener?.remove()
        historyListener = nil
        individualEntries = [:]; legacyEntries = []; lastHistoryDocument = nil
        hasMoreHistory = false; isLoadingHistory = false; legacyLoaded = false; historyLoaded = false; loadedOlderHistory = false
        listener = nil
        listeningUserID = nil
        fields = Self.emptyFields
        updated = false
    }

    func getData(subject: String? = nil, field: String? = nil, refresh: Bool = false) {
        guard let userID = Auth.auth().currentUser?.uid else {
            reset(); delegate?.reload(success: false); return
        }
        let requestedScope = (subject ?? scope?.subject ?? "Science", field ?? scope?.field ?? "Biology")
        guard StudyFirestorePrivacy.mayAccessFirestore else {
            afterPrivacyReady(userID: userID) { service in
                service.getData(subject: requestedScope.0, field: requestedScope.1, refresh: refresh)
            }
            return
        }
        if !refresh, listeningUserID == userID, scope?.subject == requestedScope.0, scope?.field == requestedScope.1, listener != nil, historyListener != nil {
            if updated { delegate?.reload(success: true) }; return
        }
        reset()
        scope = (requestedScope.0, requestedScope.1)
        listeningUserID = userID
        let generation = listenerGeneration
        let indicator = Indicator(); loadingIndicator = indicator; indicator.showIndicator()
        do {
            try StudyFirestorePrivacy.withDatabase { database in
                guard Auth.auth().currentUser?.uid == userID else { throw SourceStudyError.accountChanged }
                let root = database.collection("users").document(userID)
                // Legacy maps remain untouched and readable. New material never enlarges them.
                listener = root.collection("Past Questions").addSnapshotListener { [weak self] snapshot, error in
                    guard let self, self.isCurrent(userID, generation) else { return }
                    guard error == nil, let snapshot else { self.historyFailed(); return }
                    self.legacyEntries = snapshot.documents.flatMap { document in
                        document.data().compactMap { key, value -> docInfo? in
                            guard let data = value as? [String: Any] else { return nil }
                            let entry = docInfo(data: data, key: key, subjecID: document.documentID)
                            return entry.field.isEmpty ? nil : entry
                        }
                    }
                    self.legacyLoaded = true; self.publishHistory()
                }
                let query = root.collection(HistoryEntrySchema.collection)
                    .whereField("subject", isEqualTo: requestedScope.0).whereField("field", isEqualTo: requestedScope.1)
                    .order(by: "createdAt", descending: true).order(by: FieldPath.documentID(), descending: true)
                historyListener = query.limit(to: HistoryEntrySchema.pageSize).addSnapshotListener { [weak self] snapshot, error in
                    guard let self, self.isCurrent(userID, generation) else { return }
                    guard error == nil, let snapshot else { self.historyFailed(); return }
                    for change in snapshot.documentChanges where change.type != .removed {
                        if let entry = HistoryEntrySchema.decode(change.document.data(), id: change.document.documentID) { self.individualEntries[entry.id] = entry }
                        else { self.individualEntries.removeValue(forKey: change.document.documentID) }
                    }
                    // An item leaving a full live page may have been deleted or merely
                    // pushed onto the next page. Confirm before removing a loaded item.
                    for change in snapshot.documentChanges where change.type == .removed && !snapshot.metadata.isFromCache {
                        do {
                            try StudyFirestorePrivacy.withDatabase { database in
                                guard Auth.auth().currentUser?.uid == userID, self.listenerGeneration == generation else { throw SourceStudyError.accountChanged }
                                database.collection("users").document(userID).collection(HistoryEntrySchema.collection)
                                    .document(change.document.documentID).getDocument(source: .server) { [weak self] document, error in
                                        guard let self, self.isCurrent(userID, generation), error == nil, let document, !document.exists else { return }
                                        self.individualEntries.removeValue(forKey: document.documentID); self.publishHistory()
                                    }
                            }
                        } catch { /* Cleanup or an account switch invalidates this confirmation. */ }
                    }
                    // A short first page contains the full collection, including deletions.
                    if snapshot.documents.count < HistoryEntrySchema.pageSize && !snapshot.metadata.isFromCache {
                        let ids = Set(snapshot.documents.map(\.documentID))
                        self.individualEntries = self.individualEntries.filter { ids.contains($0.key) }
                        self.hasMoreHistory = false
                    }
                    if !self.loadedOlderHistory {
                        self.hasMoreHistory = snapshot.documents.count == HistoryEntrySchema.pageSize
                        self.lastHistoryDocument = snapshot.documents.last
                    }
                    self.historyLoaded = true; self.publishHistory()
                }
            }
        } catch { historyFailed() }
    }

    private func isCurrent(_ userID: String, _ generation: UUID) -> Bool {
        StudyFirestorePrivacy.mayAccessFirestore && Auth.auth().currentUser?.uid == userID && listeningUserID == userID && listenerGeneration == generation
    }
    /// Resume only the same account/screen request. A reset during cleanup makes
    /// old work obsolete, so it cannot recreate listeners from the old cache.
    private func afterPrivacyReady(userID: String, action: @escaping (_DocumentService) -> Void) {
        let generation = listenerGeneration
        Task { @MainActor [weak self] in
            do {
                try await StudyFirestorePrivacy.shared.waitUntilReady()
                guard let self, self.listenerGeneration == generation, Auth.auth().currentUser?.uid == userID else { return }
                action(self)
            } catch {
                guard let self, self.listenerGeneration == generation, Auth.auth().currentUser?.uid == userID else { return }
                self.delegate?.reload(success: false)
            }
        }
    }
    private func historyFailed() {
        updated = false; isLoadingHistory = false
        listener?.remove(); listener = nil; historyListener?.remove(); historyListener = nil
        loadingIndicator?.hideIndicator(completion: nil); loadingIndicator = nil
        delegate?.reload(success: false)
    }
    private func publishHistory() {
        fields = Self.emptyFields
        for entry in HistoryEntrySchema.merge(legacy: legacyEntries, individual: Array(individualEntries.values)) {
            if fields[entry.subject] == nil { fields[entry.subject] = [:] }
            fields[entry.subject]?[entry.field, default: []].append(entry)
        }
        updated = legacyLoaded && historyLoaded
        if updated {
            loadingIndicator?.hideIndicator(completion: nil); loadingIndicator = nil
            delegate?.reload(success: true)
        }
    }
    func loadMoreHistory() {
        guard StudyFirestorePrivacy.mayAccessFirestore else {
            if let uid = listeningUserID {
                afterPrivacyReady(userID: uid) { $0.getData(refresh: true) }
            }
            return
        }
        guard hasMoreHistory, !isLoadingHistory, let scope, let cursor = lastHistoryDocument,
              let uid = listeningUserID, uid == Auth.auth().currentUser?.uid else { return }
        let generation = listenerGeneration
        isLoadingHistory = true
        do {
            try StudyFirestorePrivacy.withDatabase { database in
                guard Auth.auth().currentUser?.uid == uid, listenerGeneration == generation else { throw SourceStudyError.accountChanged }
                database.collection("users").document(uid).collection(HistoryEntrySchema.collection)
                    .whereField("subject", isEqualTo: scope.subject).whereField("field", isEqualTo: scope.field)
                    .order(by: "createdAt", descending: true).order(by: FieldPath.documentID(), descending: true)
                    .start(afterDocument: cursor).limit(to: HistoryEntrySchema.pageSize).getDocuments { [weak self] snapshot, error in
                        guard let self, self.isCurrent(uid, generation) else { return }
                        self.isLoadingHistory = false
                        guard error == nil, let snapshot else { self.delegate?.reload(success: false); return }
                        for document in snapshot.documents {
                            if let entry = HistoryEntrySchema.decode(document.data(), id: document.documentID) { self.individualEntries[entry.id] = entry }
                        }
                        self.loadedOlderHistory = true
                        self.lastHistoryDocument = snapshot.documents.last ?? cursor
                        self.hasMoreHistory = snapshot.documents.count == HistoryEntrySchema.pageSize
                        self.publishHistory()
                    }
            }
        } catch { isLoadingHistory = false; delegate?.reload(success: false) }
    }

    /// One stable document per result. Repeating an explicit save targets the same
    /// identity; old subject maps are neither copied nor destructively migrated.
    @MainActor
    func saveHistoryEntry(userID: String, id: String, subject: String, entry: [String: Any]) async throws {
        try await StudyFirestorePrivacy.shared.waitUntilReady()
        guard Auth.auth().currentUser?.uid == userID else { throw SourceStudyError.accountChanged }
        let data = try HistoryEntrySchema.payload(entry, id: id, subject: subject)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let callback = StudyCallback<Result<Void, Error>> { continuation.resume(with: $0) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 25) { callback.finish(.failure(URLError(.timedOut))) }
            do {
                try StudyFirestorePrivacy.withDatabase { database in
                    guard Auth.auth().currentUser?.uid == userID else { throw SourceStudyError.accountChanged }
                    database.collection("users").document(userID).collection(HistoryEntrySchema.collection).document(id).setData(data) { error in
                        guard StudyFirestorePrivacy.mayAccessFirestore, Auth.auth().currentUser?.uid == userID else { callback.finish(.failure(SourceStudyError.accountChanged)); return }
                        if let error { callback.finish(.failure(error)) } else { callback.finish(.success(())) }
                    }
                }
            } catch { callback.finish(.failure(error)) }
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
        Task {
            do {
                try await saveHistoryEntry(userID: userID, id: UUID().uuidString, subject: subject, entry: entry)
                await MainActor.run {
                    let isCurrent = Auth.auth().currentUser?.uid == userID
                    if let completion { completion(isCurrent) } else if isCurrent { self.delegate?.reload(success: true) }
                }
            } catch {
                await MainActor.run { if let completion { completion(false) } else if Auth.auth().currentUser?.uid == userID { self.delegate?.reload(success: false) } }
            }
        }
    }

    func deletePastQuestion(doc: docInfo) {
        guard let userID = Auth.auth().currentUser?.uid,
              LegacyHistoryValidation.isDocumentID(doc.subject), LegacyHistoryValidation.isFieldName(doc.id) else {
            delegate?.reload(success: false); return
        }
        guard StudyFirestorePrivacy.mayAccessFirestore else {
            afterPrivacyReady(userID: userID) { $0.deletePastQuestion(doc: doc) }
            return
        }
        let completion: (Error?) -> Void = { [weak self] error in
            guard let self, StudyFirestorePrivacy.mayAccessFirestore, Auth.auth().currentUser?.uid == userID else { return }
            if error == nil {
                self.individualEntries.removeValue(forKey: doc.id)
                self.legacyEntries.removeAll { $0.id == doc.id && $0.subject == doc.subject }
                self.publishHistory()
            } else { self.delegate?.reload(success: false) }
        }
        do {
            try StudyFirestorePrivacy.withDatabase { database in
                guard Auth.auth().currentUser?.uid == userID else { throw SourceStudyError.accountChanged }
                let root = database.collection("users").document(userID)
                if doc.isIndividualEntry {
                    let batch = database.batch()
                    batch.deleteDocument(root.collection(HistoryEntrySchema.collection).document(doc.id))
                    if legacyEntries.contains(where: { $0.id == doc.id && $0.subject == doc.subject }) {
                        batch.updateData([FieldPath([doc.id]): FieldValue.delete()], forDocument: root.collection("Past Questions").document(doc.subject))
                    }
                    batch.commit(completion: completion)
                }
                else { root.collection("Past Questions").document(doc.subject).updateData([FieldPath([doc.id]): FieldValue.delete()], completion: completion) }
            }
        } catch { completion(error) }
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

/// Bounds an ordinary generated entry; recovered subject maps remain readable.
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


/// Pure schema/merge helpers shared by the paginated reader and both generators.
enum HistoryEntrySchema {
    static let collection = "historyEntries"
    static let pageSize = 50
    static func payload(_ entry: [String: Any], id: String, subject: String) throws -> [String: Any] {
        guard subject.utf8.count <= 200, let created = entry["createdAt"] as? Double,
              created.isFinite, created >= 0, created < 100_000_000_000 else { throw CocoaError(.coderReadCorrupt) }
        return try validatedPayload(entry, id: id, subject: subject)
    }
    // Older entries remain readable even if their date or subject predates the
    // current server write limits. Opening history never migrates it implicitly.
    private static func validatedPayload(_ entry: [String: Any], id: String, subject: String) throws -> [String: Any] {
        guard LegacyHistoryValidation.isDocumentID(id), LegacyHistoryValidation.isDocumentID(subject),
              let text = entry["text"] as? String, !text.isEmpty, text.utf8.count <= 256_000,
              let field = entry["field"] as? String, !field.isEmpty, field.utf8.count <= 1_000,
              let type = entry["docType"] as? String, ["html", "Latex", "txt", "sourceStudySet"].contains(type),
              let created = entry["createdAt"] as? Double, created.isFinite,
              let question = entry["question"] as? String, question.utf8.count <= 128_000,
              let questionType = entry["questionType"] as? String, questionType.utf8.count <= 1_000,
              let topic = entry["questionTopic"] as? String, topic.utf8.count <= 8_000,
              let date = entry["date"] as? String, date.utf8.count <= 100 else { throw CocoaError(.coderReadCorrupt) }
        let result: [String: Any] = ["schemaVersion": 1, "subject": subject, "field": field, "text": text, "docType": type,
            "createdAt": created, "question": question, "questionType": questionType, "questionTopic": topic, "date": date]
        guard try JSONSerialization.data(withJSONObject: result).count <= 500_000 else { throw CocoaError(.fileWriteUnknown) }
        return result
    }
    static func decode(_ data: [String: Any], id: String) -> docInfo? {
        guard data["schemaVersion"] as? Int == 1, let subject = data["subject"] as? String,
              (try? validatedPayload(data, id: id, subject: subject)) != nil else { return nil }
        var entry = docInfo(data: data, key: id, subjecID: subject)
        entry.isIndividualEntry = true
        return entry
    }
    static func merge(legacy: [docInfo], individual: [docInfo]) -> [docInfo] {
        // Explicit copies with matching subject/id use the individual entry;
        // distinct original IDs are retained, even if their text happens to match.
        var values: [String: docInfo] = [:]
        for entry in legacy + individual { values[entry.subject + "\u{0}" + entry.id] = entry }
        return values.values.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date > $1.date }
    }
}
