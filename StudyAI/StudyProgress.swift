import Foundation
import Combine
import CryptoKit
import FirebaseAuth
import FirebaseFirestore
import Network

struct SavedStudyRound: Codable, Identifiable, Equatable {
    var id: String { test.id }
    let test: APPracticeTest
    var session: APTestSession
    var attemptID: UUID
    var updatedAt: Date
    var sourceStudySet: ImportedStudySet? = nil

    var isValid: Bool {
        guard !test.id.isEmpty, test.id.count <= 200, test.id.utf8.count <= 800,
              test.title.count <= 300, test.title.utf8.count <= 1_200,
              test.summary.utf8.count <= 8_000, test.courseID.utf8.count <= 200, updatedAt.timeIntervalSince1970.isFinite,
              !test.questions.isEmpty, test.questions.count <= 100, session.hasOriginalQuestions(of: test),
              Set(test.questions.map(\.id)).count == test.questions.count,
              !session.questions.isEmpty, session.questions.count <= test.questions.count,
              session.questions.indices.contains(session.currentIndex),
              Set(session.questions.map(\.id)).count == session.questions.count,
              session.questions.allSatisfy({ test.questions.contains($0) }),
              session.selectedAnswers.allSatisfy({ id, index in session.questions.contains { $0.id == id && $0.options.indices.contains(index) } }) else { return false }
        if let sourceStudySet, sourceStudySet.practiceTest != test || (try? sourceStudySet.encodedDocument()) == nil { return false }
        return test.questions.allSatisfy {
            !$0.id.isEmpty && $0.id.utf8.count <= 800 && !$0.prompt.isEmpty && $0.prompt.count <= 2_000 && $0.prompt.utf8.count <= 8_000 && $0.options.count == 4
            && $0.options.allSatisfy { !$0.isEmpty && $0.count <= 1_000 && $0.utf8.count <= 4_000 }
            && $0.options.indices.contains($0.correctOptionIndex) && $0.explanation.count <= 4_000 && $0.explanation.utf8.count <= 16_000
        }
    }
}

struct StudyAttempt: Codable, Identifiable, Equatable {
    let id: UUID
    let test: APPracticeTest
    let questions: [APTestQuestion]
    let answers: [String: Int]
    let completedAt: Date
    var score: Int { questions.filter { answers[$0.id] == $0.correctOptionIndex }.count }
}

struct StudyReviewItem: Identifiable {
    var id: String { question.id }
    let question: APTestQuestion
    let courseID: String
    let testTitle: String
    var lastReviewed: Date
    var correctStreak: Int
    var needsReview: Bool
    var dueAt: Date
}

/// Each entity syncs independently; attempts are immutable and retries reuse IDs.
struct StudyProgressDocument: Codable, Equatable {
    let id: String
    let kind: String
    let updatedAt: Date
    let payload: Data?

    static func key(_ kind: String, _ id: String) -> String {
        kind + "-" + SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

protocol StudyProgressSyncing {
    func fetch(userID: String) async throws -> [StudyProgressDocument]
    func upload(_ document: StudyProgressDocument, userID: String) async throws -> StudyProgressDocument
}

struct FirebaseStudyProgressSync: StudyProgressSyncing {
    func fetch(userID: String) async throws -> [StudyProgressDocument] {
        guard Auth.auth().currentUser?.uid == userID else { throw CancellationError() }
        let snapshot = try await Firestore.firestore().collection("users").document(userID).collection("studyProgress").order(by: "updatedAt", descending: true).limit(to: 500).getDocuments(source: .server)
        return snapshot.documents.compactMap { document in
            guard let text = document.data()["record"] as? String, text.utf8.count <= 700_000,
                  let data = text.data(using: .utf8), let record = try? JSONDecoder().decode(StudyProgressDocument.self, from: data),
                  record.id == document.documentID else { return nil }
            return record
        }
    }

    func upload(_ document: StudyProgressDocument, userID: String) async throws -> StudyProgressDocument {
        guard Auth.auth().currentUser?.uid == userID else { throw CancellationError() }
        let data = try JSONEncoder().encode(document)
        guard data.count <= 700_000, let text = String(data: data, encoding: .utf8) else { throw CocoaError(.fileWriteUnknown) }
        let database = Firestore.firestore()
        let reference = database.collection("users").document(userID).collection("studyProgress").document(document.id)
        let accepted: String = try await withCheckedThrowingContinuation { continuation in
            database.runTransaction({ transaction, errorPointer in
                do {
                    guard Auth.auth().currentUser?.uid == userID else { throw CancellationError() }
                    let existing = try transaction.getDocument(reference)
                    if let oldText = existing.data()?["record"] as? String, let oldData = oldText.data(using: .utf8),
                       let old = try? JSONDecoder().decode(StudyProgressDocument.self, from: oldData), StudyProgressValidation.valid(old), old.id == document.id, old.updatedAt > document.updatedAt {
                        return oldText
                    }
                    transaction.setData(["record": text, "updatedAt": Timestamp(date: document.updatedAt)], forDocument: reference)
                    return text
                } catch { errorPointer?.pointee = error as NSError; return nil }
            }) { result, error in
                if let error { continuation.resume(throwing: error) }
                else if let result = result as? String { continuation.resume(returning: result) }
                else { continuation.resume(throwing: CocoaError(.coderReadCorrupt)) }
            }
        }
        return try JSONDecoder().decode(StudyProgressDocument.self, from: Data(accepted.utf8))
    }
}

@MainActor final class StudyProgressStore: ObservableObject {
    static let shared: StudyProgressStore = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--preview-") }) {
            let directory = defaultDirectory.appendingPathComponent("previews")
            if !ProcessInfo.processInfo.arguments.contains("--preserve-progress-preview") { try? FileManager.default.removeItem(at: directory) }
            return StudyProgressStore(directory: directory, userID: { nil }, observeAuth: false, sync: nil)
        }
        #endif
        return StudyProgressStore()
    }()
    static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("StudyProgress", isDirectory: true)
    }

    @Published private(set) var rounds: [SavedStudyRound] = []
    @Published private(set) var attempts: [StudyAttempt] = []
    @Published private(set) var offlineSets: [ImportedStudySet] = []
    @Published private(set) var isSyncing = false
    @Published private(set) var pendingCount = 0
    @Published private(set) var accountRevision = 0
    @Published private(set) var checkpointRevision = 0
    @Published var errorMessage: String?
    private(set) var activeUserID: String?
    private struct DiskState: Codable {
        var documents: [String: StudyProgressDocument] = [:]
        var pending: Set<String> = []
    }
    private var state = DiskState()
    private let directory: URL
    private let userID: () -> String?
    private let syncClient: StudyProgressSyncing?
    private var authListener: AuthStateDidChangeListenerHandle?
    private var networkMonitor: NWPathMonitor?
    private var revision = 0
    private var storageReadable = true
    private let automaticallySync: Bool
    private var syncTask: Task<Void, Never>?
    private var syncTaskID: UUID?

    init(directory: URL? = nil, userID: @escaping () -> String? = { Auth.auth().currentUser?.uid }, observeAuth: Bool = true, sync: StudyProgressSyncing? = FirebaseStudyProgressSync(), automaticallySync: Bool = true) {
        self.directory = directory ?? Self.defaultDirectory; self.userID = userID; self.syncClient = sync; self.automaticallySync = automaticallySync
        activeUserID = userID()
        load()
        if observeAuth {
            authListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
                let uid = user?.uid
                Task { @MainActor [weak self] in self?.receiveAuthState(uid) }
            }
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { [weak self] path in
                if path.status == .satisfied { Task { @MainActor [weak self] in self?.requestSync() } }
            }
            monitor.start(queue: DispatchQueue(label: "StudyAI.progress.connection"))
            networkMonitor = monitor
        }
    }

    deinit {
        networkMonitor?.cancel()
        syncTask?.cancel()
        if let authListener { Auth.auth().removeStateDidChangeListener(authListener) }
    }

    func receiveAuthState(_ uid: String?) {
        guard uid == userID() else { return }
        guard uid != activeUserID else { requestSync(); return }
        revision += 1; accountRevision += 1; syncTask?.cancel(); syncTask = nil; syncTaskID = nil; isSyncing = false
        activeUserID = uid; storageReadable = true; state = DiskState(); rounds = []; attempts = []; offlineSets = []; errorMessage = nil
        load(); requestSync()
    }

    private var file: URL {
        directory.appendingPathComponent(StudyProgressDocument.key("account", activeUserID ?? "guest") + ".json")
    }
    private func load() {
        do {
            if FileManager.default.fileExists(atPath: file.path) {
                let handle = try FileHandle(forReadingFrom: file)
                defer { try? handle.close() }
                let data = try handle.read(upToCount: 30_000_001) ?? Data()
                guard data.count <= 30_000_000 else { throw CocoaError(.fileReadTooLarge) }
                state = try JSONDecoder().decode(DiskState.self, from: data)
                state.documents = state.documents.filter { valid($0.value) && $0.key == $0.value.id }
                state.pending.formIntersection(state.documents.keys)
            }
            publish()
        } catch { storageReadable = false; errorMessage = "Saved progress couldn't be opened. Your existing file has been kept." }
    }
    @discardableResult private func persist() -> Bool {
        guard storageReadable else { return false }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(state)
            guard data.count <= 30_000_000 else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch { errorMessage = "Progress couldn't be saved on this device. Free some storage and try again before closing."; return false }
    }
    private func publish() {
        rounds = state.documents.values.filter { $0.kind == "round" }.compactMap { $0.payload.flatMap { try? JSONDecoder().decode(SavedStudyRound.self, from: $0) } }.sorted { $0.updatedAt > $1.updatedAt }
        attempts = state.documents.values.filter { $0.kind == "attempt" }.compactMap { $0.payload.flatMap { try? JSONDecoder().decode(StudyAttempt.self, from: $0) } }.sorted { $0.completedAt > $1.completedAt }
        offlineSets = state.documents.values.filter { $0.kind == "set" }.compactMap { $0.payload.flatMap { try? JSONDecoder().decode(ImportedStudySet.self, from: $0) } }.sorted { $0.createdAt > $1.createdAt }
        pendingCount = state.pending.count
        checkpointRevision += 1
    }
    private func valid(_ record: StudyProgressDocument) -> Bool { StudyProgressValidation.valid(record) }
    @discardableResult private func put<T: Encodable>(_ value: T?, kind: String, id: String, now: Date = Date()) -> Bool {
        guard activeUserID == userID() else { receiveAuthState(userID()); return false }
        do {
            let document = StudyProgressDocument(id: StudyProgressDocument.key(kind, id), kind: kind, updatedAt: now, payload: try value.map { try JSONEncoder().encode($0) })
            guard valid(document) else { return false }
            let old = state
            state.documents[document.id] = document; state.pending.insert(document.id)
            guard persist() else { state = old; return false }
            errorMessage = nil; publish(); requestSync()
            return true
        } catch { errorMessage = "This study session couldn't be saved. Please try again."; return false }
    }
    func checkpoint<T: Decodable>(id: String, as type: T.Type) -> T? {
        guard activeUserID == userID(), let data = state.documents[StudyProgressDocument.key("checkpoint", id)]?.payload else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
    @discardableResult func saveCheckpoint<T: Encodable>(_ value: T, id: String) -> Bool {
        put(value, kind: "checkpoint", id: id)
    }

    func savedRound(for test: APPracticeTest) -> SavedStudyRound? {
        guard activeUserID == userID() else { return nil }
        return rounds.first { $0.test == test && $0.isValid }
    }
    @discardableResult func saveRound(_ round: SavedStudyRound) -> Bool { put(round, kind: "round", id: round.id, now: round.updatedAt) }
    @discardableResult func complete(_ round: SavedStudyRound) -> Bool {
        guard round.isValid, round.session.isSubmitted else { return false }
        let attempt = StudyAttempt(id: round.attemptID, test: round.test, questions: round.session.questions, answers: round.session.selectedAnswers, completedAt: round.updatedAt)
        if !attempts.contains(where: { $0.id == attempt.id }), !put(attempt, kind: "attempt", id: attempt.id.uuidString, now: attempt.completedAt) { return false }
        return saveRound(round)
    }
    @discardableResult func saveOffline(_ set: ImportedStudySet) -> Bool {
        guard offlineSets.count < 20 || hasOfflineSet(set.id) else { errorMessage = "Remove an offline set before adding another. You can keep 20 downloaded sets."; return false }
        return put(set, kind: "set", id: set.id.uuidString)
    }
    func hasOfflineSet(_ id: UUID) -> Bool { activeUserID == userID() && offlineSets.contains { $0.id == id } }
    func removeOffline(_ id: UUID) { _ = put(Optional<ImportedStudySet>.none, kind: "set", id: id.uuidString) }
    func removeRound(_ id: String) { _ = put(Optional<SavedStudyRound>.none, kind: "round", id: id) }

    func requestSync() {
        guard automaticallySync, storageReadable, !isSyncing, syncTask == nil, activeUserID == userID(), activeUserID != nil, syncClient != nil else { return }
        let taskID = UUID()
        syncTaskID = taskID
        syncTask = Task { [weak self] in
            await self?.synchronize()
            guard let self, self.syncTaskID == taskID else { return }
            self.syncTask = nil; self.syncTaskID = nil
            if self.errorMessage == nil && self.pendingCount > 0 { self.requestSync() }
        }
    }
    func synchronize() async {
        guard storageReadable, !isSyncing, let uid = activeUserID, userID() == uid, let syncClient else { return }
        let token = revision
        isSyncing = true
        defer { if revision == token { isSyncing = false } }
        do {
            let remote = try await syncClient.fetch(userID: uid)
            guard revision == token, userID() == uid, !Task.isCancelled else { return }
            let beforeMerge = state
            for document in remote where valid(document) {
                let local = state.documents[document.id]
                if local == nil || document.updatedAt > local!.updatedAt {
                    state.documents[document.id] = document; state.pending.remove(document.id)
                }
            }
            guard persist() else { state = beforeMerge; publish(); throw ProgressSyncError.localPersistence }
            publish()
            // Capture each record. A newer edit made during upload stays queued.
            for id in Array(state.pending).sorted() {
                guard let document = state.documents[id] else { continue }
                let accepted = try await syncClient.upload(document, userID: uid)
                guard revision == token, userID() == uid, !Task.isCancelled else { return }
                guard accepted.id == id, valid(accepted),
                      accepted == document || accepted.updatedAt > document.updatedAt else { throw CocoaError(.coderReadCorrupt) }
                let beforeAcknowledgment = state
                if state.documents[id] == document {
                    state.documents[id] = accepted
                    state.pending.remove(id)
                }
                guard persist() else { state = beforeAcknowledgment; publish(); throw ProgressSyncError.localPersistence }
                publish()
            }
            if revision == token { errorMessage = nil }
        } catch {
            guard revision == token, userID() == uid else { return }
            if error is ProgressSyncError { return }
            errorMessage = "Saved on this device. Sync will retry when you're online; you can keep studying."
        }
    }

    var reviewItems: [StudyReviewItem] {
        var items: [String: StudyReviewItem] = [:]
        for attempt in attempts.sorted(by: { $0.completedAt < $1.completedAt }) {
            for question in attempt.questions {
                let correct = attempt.answers[question.id] == question.correctOptionIndex
                let previous = items[question.id]
                let streak = correct ? (previous?.correctStreak ?? 0) + 1 : 0
                let days = [1, 3, 7, 14][min(max(streak - 1, 0), 3)]
                items[question.id] = StudyReviewItem(question: question, courseID: attempt.test.courseID, testTitle: attempt.test.title,
                    lastReviewed: attempt.completedAt, correctStreak: streak, needsReview: !correct,
                    dueAt: correct ? attempt.completedAt.addingTimeInterval(Double(days) * 86_400) : attempt.completedAt)
            }
        }
        return items.values.sorted { $0.dueAt == $1.dueAt ? $0.id < $1.id : $0.dueAt < $1.dueAt }
    }
    func weakSpots(courseID: String) -> [StudyReviewItem] { reviewItems.filter { $0.courseID == courseID && $0.needsReview } }
    func reviewTest(courseID: String, minutes: Int = 10, daily: Bool = false, now: Date = Date()) -> APPracticeTest? {
        let limit = min(10, max(2, minutes / 2))
        let history = reviewItems.filter { $0.courseID == courseID }
        var questions = Array(history.filter { daily ? $0.dueAt <= now : $0.needsReview }.prefix(limit).map(\.question))
        if daily {
            let seen = Set(history.map(\.id))
            let pool = APPracticeTestCatalog.tests(forCourseID: courseID).flatMap(\.questions)
                + offlineSets.filter { ($0.selection.courseID ?? "") == courseID }.flatMap { $0.practiceTest.questions }
            // Reserve space for new material when it exists, while keeping the earliest reviews.
            let unseen = pool.filter { !seen.contains($0.id) }
            if !unseen.isEmpty { questions = Array(questions.prefix(max(1, limit * 3 / 5))) }
            for question in unseen where questions.count < limit && !questions.contains(where: { $0.id == question.id }) { questions.append(question) }
        }
        guard !questions.isEmpty else { return nil }
        let digest = StudyProgressDocument.key("session", questions.map(\.id).joined(separator: ":"))
        return APPracticeTest(id: digest, title: daily ? "Your \(minutes)-minute mix" : "Fix my weak spots", courseID: courseID,
                              summary: daily ? "A mix of review and fresh practice. Take the time you need." : "Another chance at the ideas that tripped you up.", questions: questions)
    }
}

private enum StudyProgressValidation {
    static func valid(_ record: StudyProgressDocument) -> Bool {
        guard record.id.hasPrefix(record.kind + "-"), record.id.utf8.count == record.kind.utf8.count + 65,
              record.id.suffix(64).utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              ["round", "attempt", "set", "checkpoint"].contains(record.kind), record.updatedAt.timeIntervalSince1970.isFinite else { return false }
        guard let payload = record.payload else { return true }
        guard payload.count <= 450_000 else { return false }
        switch record.kind {
        case "checkpoint": return payload.count <= 100_000 && (try? JSONSerialization.jsonObject(with: payload, options: .fragmentsAllowed)) != nil
        case "round":
            guard let value = try? JSONDecoder().decode(SavedStudyRound.self, from: payload) else { return false }
            return value.isValid && record.id == StudyProgressDocument.key("round", value.id)
        case "attempt":
            guard let value = try? JSONDecoder().decode(StudyAttempt.self, from: payload), value.questions.count <= 100,
                  !value.questions.isEmpty, Set(value.questions.map(\.id)).count == value.questions.count else { return false }
            var session = APTestSession(test: value.test)
            for (id, answer) in value.answers { session.select(optionIndex: answer, forQuestionID: id) }
            return value.answers.allSatisfy { id, index in value.questions.contains { $0.id == id && $0.options.indices.contains(index) } }
                && value.completedAt.timeIntervalSince1970.isFinite
                && value.questions.allSatisfy { value.test.questions.contains($0) }
                && SavedStudyRound(test: value.test, session: session, attemptID: value.id, updatedAt: value.completedAt).isValid
                && record.id == StudyProgressDocument.key("attempt", value.id.uuidString)
        case "set":
            guard let value = try? JSONDecoder().decode(ImportedStudySet.self, from: payload), (try? value.encodedDocument()) != nil else { return false }
            return record.id == StudyProgressDocument.key("set", value.id.uuidString)
        default: return false
        }
    }
}

private enum ProgressSyncError: Error { case localPersistence }
