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
struct StudyProgressDocument: Codable, Equatable, Identifiable {
    let id: String
    let kind: String
    let updatedAt: Date
    let payload: Data?
    var serverRevision: Int? = nil
    var mutationID: UUID? = nil
    var version: Int { serverRevision ?? 0 }

    static func key(_ kind: String, _ id: String) -> String {
        kind + "-" + SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

protocol StudyProgressSyncing {
    func fetch(userID: String) async throws -> [StudyProgressDocument]
    func upload(_ document: StudyProgressDocument, userID: String) async throws -> StudyProgressDocument
}

/// Mutation identity handles lost acknowledgments; Firestore transaction revisions,
/// rather than a device clock, decide whether a mutable edit is still current.
enum StudyProgressRevision {
    static func accept(_ proposed: StudyProgressDocument, existing: StudyProgressDocument?) throws -> StudyProgressDocument {
        guard StudyProgressValidation.valid(proposed), proposed.mutationID != nil else { throw CocoaError(.coderReadCorrupt) }
        if let existing {
            guard StudyProgressValidation.valid(existing), existing.id == proposed.id else { throw CocoaError(.coderReadCorrupt) }
            if existing.mutationID == proposed.mutationID {
                guard existing.kind == proposed.kind, existing.payload == proposed.payload else { throw CocoaError(.coderReadCorrupt) }
                return existing
            }
            if existing.version == 0 && proposed.serverRevision == nil && existing.payload != proposed.payload { return existing }
            if existing.version != proposed.version { return existing }
        } else if proposed.version != 0 { throw CocoaError(.coderReadCorrupt) }
        guard (existing?.version ?? 0) < 1_000_000_000 else { throw CocoaError(.fileWriteUnknown) }
        var accepted = proposed
        accepted.serverRevision = (existing?.version ?? 0) + 1
        return accepted
    }
}

struct StudyProgressPage {
    let documents: [StudyProgressDocument]
    let nextCursor: String?
}

enum StudyProgressPagination {
    static func collect(fetch: (String?) async throws -> StudyProgressPage) async throws -> [StudyProgressDocument] {
        var result: [StudyProgressDocument] = []
        var cursor: String?
        var seen = Set<String>()
        var ids = Set<String>()
        var bytes = 0
        repeat {
            try Task.checkCancellation()
            let page = try await fetch(cursor)
            for document in page.documents where ids.insert(document.id).inserted {
                bytes += (document.payload?.count ?? 0) + 500
                guard bytes <= 30_000_000 else { throw CocoaError(.fileReadTooLarge) }
                result.append(document)
            }
            cursor = page.nextCursor
            if let cursor, !seen.insert(cursor).inserted { throw CocoaError(.coderReadCorrupt) }
        } while cursor != nil
        return result
    }
}

struct FirebaseStudyProgressSync: StudyProgressSyncing {
    @MainActor
    func fetch(userID: String) async throws -> [StudyProgressDocument] {
        try await StudyFirestorePrivacy.shared.waitUntilReady()
        guard Auth.auth().currentUser?.uid == userID else { throw CancellationError() }
        var last: DocumentSnapshot?
        return try await StudyProgressPagination.collect { _ in
            guard StudyFirestorePrivacy.mayAccessFirestore, Auth.auth().currentUser?.uid == userID else { throw CancellationError() }
            let snapshot: QuerySnapshot = try await withCheckedThrowingContinuation { continuation in
                do {
                    try StudyFirestorePrivacy.withDatabase { database in
                        guard Auth.auth().currentUser?.uid == userID else { throw CancellationError() }
                        var query = database.collection("users").document(userID).collection("studyProgress")
                            .order(by: FieldPath.documentID()).limit(to: 50)
                        if let last { query = query.start(afterDocument: last) }
                        query.getDocuments(source: .server) { snapshot, error in
                            if let error { continuation.resume(throwing: error) }
                            else if let snapshot { continuation.resume(returning: snapshot) }
                            else { continuation.resume(throwing: CocoaError(.coderReadCorrupt)) }
                        }
                    }
                } catch { continuation.resume(throwing: error) }
            }
            guard StudyFirestorePrivacy.mayAccessFirestore, Auth.auth().currentUser?.uid == userID else { throw CancellationError() }
            last = snapshot.documents.last
            let records = snapshot.documents.compactMap { document -> StudyProgressDocument? in
                guard let text = document.data()["record"] as? String, text.utf8.count <= 700_000,
                      let record = try? JSONDecoder().decode(StudyProgressDocument.self, from: Data(text.utf8)),
                      record.id == document.documentID, StudyProgressValidation.valid(record) else { return nil }
                return record
            }
            return StudyProgressPage(documents: records, nextCursor: snapshot.documents.count == 50 ? last?.documentID : nil)
        }
    }

    @MainActor
    func upload(_ document: StudyProgressDocument, userID: String) async throws -> StudyProgressDocument {
        try await StudyFirestorePrivacy.shared.waitUntilReady()
        guard Auth.auth().currentUser?.uid == userID else { throw CancellationError() }
        let accepted: String = try await withCheckedThrowingContinuation { continuation in
            do {
                try StudyFirestorePrivacy.withDatabase { database in
                    guard Auth.auth().currentUser?.uid == userID else { throw CancellationError() }
                    let reference = database.collection("users").document(userID).collection("studyProgress").document(document.id)
                    database.runTransaction({ transaction, errorPointer in
                        do {
                            guard StudyFirestorePrivacy.mayAccessFirestore, Auth.auth().currentUser?.uid == userID else { throw CancellationError() }
                            let snapshot = try transaction.getDocument(reference)
                            var existing: StudyProgressDocument?
                            if snapshot.exists {
                                guard let text = snapshot.data()?["record"] as? String, text.utf8.count <= 700_000 else { throw CocoaError(.coderReadCorrupt) }
                                existing = try JSONDecoder().decode(StudyProgressDocument.self, from: Data(text.utf8))
                            }
                            let accepted = try StudyProgressRevision.accept(document, existing: existing)
                            let data = try JSONEncoder().encode(accepted)
                            guard data.count <= 700_000 else { throw CocoaError(.fileWriteUnknown) }
                            let text = String(decoding: data, as: UTF8.self)
                            if accepted != existing {
                                transaction.setData(["record": text, "revision": accepted.version, "updatedAt": FieldValue.serverTimestamp()], forDocument: reference)
                            }
                            return text
                        } catch { errorPointer?.pointee = error as NSError; return nil }
                    }) { result, error in
                        if let error { continuation.resume(throwing: error) }
                        else if let result = result as? String { continuation.resume(returning: result) }
                        else { continuation.resume(throwing: CocoaError(.coderReadCorrupt)) }
                    }
                }
            } catch { continuation.resume(throwing: error) }
        }
        guard StudyFirestorePrivacy.mayAccessFirestore, Auth.auth().currentUser?.uid == userID else { throw CancellationError() }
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
    @Published private(set) var conflicts: [StudyProgressDocument] = []
    @Published private(set) var accountRevision = 0
    @Published private(set) var checkpointRevision = 0
    @Published var errorMessage: String?
    private(set) var activeUserID: String?
    private struct DiskState: Codable {
        var documents: [String: StudyProgressDocument] = [:]
        var pending: Set<String> = []
        var conflicts: [String: StudyProgressDocument] = [:]
        init() {}
        enum CodingKeys: String, CodingKey { case documents, pending, conflicts }
        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            documents = try values.decode([String: StudyProgressDocument].self, forKey: .documents)
            pending = try values.decode(Set<String>.self, forKey: .pending)
            conflicts = try values.decodeIfPresent([String: StudyProgressDocument].self, forKey: .conflicts) ?? [:]
        }
    }
    private var state = DiskState()
    private let directory: URL
    private let userID: () -> String?
    private let syncClient: StudyProgressSyncing?
    private var authListener: AuthStateDidChangeListenerHandle?
    private var networkMonitor: NWPathMonitor?
    private var revision = 0
    private var storageReadable = true
    private var erasedAccounts = Set<String>()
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
        activeUserID = uid; storageReadable = true; state = DiskState(); rounds = []; attempts = []; offlineSets = []; conflicts = []; errorMessage = nil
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
                state.conflicts = state.conflicts.filter { state.pending.contains($0.key) && $0.key == $0.value.id && valid($0.value) }
                // Older local files have no retry identity or revision. Preserve
                // their queued payload and let the first server transaction decide.
                for id in state.pending where state.documents[id]?.mutationID == nil { state.documents[id]?.mutationID = UUID() }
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
        conflicts = state.conflicts.values.sorted { $0.id < $1.id }
        checkpointRevision += 1
    }
    private func valid(_ record: StudyProgressDocument) -> Bool { StudyProgressValidation.valid(record) }
    @discardableResult private func put<T: Encodable>(_ value: T?, kind: String, id: String, now: Date = Date()) -> Bool {
        guard activeUserID == userID() else { receiveAuthState(userID()); return false }
        guard activeUserID.map({ !erasedAccounts.contains($0) }) ?? true else { return false }
        do {
            let key = StudyProgressDocument.key(kind, id)
            let document = StudyProgressDocument(id: key, kind: kind, updatedAt: now, payload: try value.map { try JSONEncoder().encode($0) }, serverRevision: state.documents[key].map(\.version), mutationID: UUID())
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
        guard automaticallySync, storageReadable, !isSyncing, syncTask == nil, activeUserID == userID(), activeUserID != nil, !erasedAccounts.contains(activeUserID!), syncClient != nil else { return }
        let taskID = UUID()
        syncTaskID = taskID
        syncTask = Task { [weak self] in
            await self?.synchronize()
            guard let self, self.syncTaskID == taskID else { return }
            self.syncTask = nil; self.syncTaskID = nil
            if self.errorMessage == nil && self.pendingCount > 0 && self.conflicts.isEmpty { self.requestSync() }
        }
    }
    func synchronize() async {
        guard storageReadable, !isSyncing, let uid = activeUserID, userID() == uid, !erasedAccounts.contains(uid), let syncClient else { return }
        let token = revision
        isSyncing = true
        defer { if revision == token { isSyncing = false } }
        do {
            let remote = try await syncClient.fetch(userID: uid)
            guard revision == token, userID() == uid, !Task.isCancelled else { return }
            let beforeMerge = state
            for document in remote where valid(document) {
                if let local = state.documents[document.id], state.pending.contains(document.id) {
                    if document.mutationID == local.mutationID && document.payload == local.payload && document.version >= local.version {
                        state.documents[document.id] = document; state.pending.remove(document.id); state.conflicts.removeValue(forKey: document.id)
                    } else if document.version != local.version || (document.version == 0 && document.payload != local.payload) {
                        state.conflicts[document.id] = document
                    }
                } else if state.documents[document.id] == nil || document.version >= state.documents[document.id]!.version {
                    state.documents[document.id] = document
                }
            }
            guard persist() else { state = beforeMerge; publish(); throw ProgressSyncError.localPersistence }
            publish()
            // Capture each record. A newer edit made during upload stays queued.
            for id in Array(state.pending).sorted() {
                guard state.conflicts[id] == nil, let document = state.documents[id] else { continue }
                let accepted = try await syncClient.upload(document, userID: uid)
                guard revision == token, userID() == uid, !Task.isCancelled else { return }
                guard accepted.id == id, valid(accepted), accepted.version >= document.version else { throw CocoaError(.coderReadCorrupt) }
                let beforeAcknowledgment = state
                let confirmsMutation = accepted.mutationID == document.mutationID && accepted.payload == document.payload && accepted.version > document.version
                if confirmsMutation {
                    if state.documents[id] == document {
                        state.documents[id] = accepted; state.pending.remove(id); state.conflicts.removeValue(forKey: id)
                    } else if state.documents[id]?.version == document.version {
                        // A local edit during this upload inherits its accepted
                        // base revision and remains queued with its own identity.
                        state.documents[id]?.serverRevision = accepted.serverRevision
                    }
                } else {
                    state.conflicts[id] = accepted
                }
                guard persist() else { state = beforeAcknowledgment; publish(); throw ProgressSyncError.localPersistence }
                publish()
            }
            if revision == token { errorMessage = conflicts.isEmpty ? nil : "Progress changed on another device. Both versions have been kept; choose which one to use below." }
        } catch {
            guard revision == token, userID() == uid else { return }
            if error is ProgressSyncError { return }
            errorMessage = "Saved on this device. Sync will retry when you're online; you can keep studying."
        }
    }

    /// Call immediately after the server accepts account erasure, before sign-out.
    /// In-flight callbacks and local editors cannot recreate the erased account file.
    func eraseLocalAccountData(userID uid: String) throws {
        erasedAccounts.insert(uid)
        if activeUserID == uid {
            revision += 1; accountRevision += 1; syncTask?.cancel(); syncTask = nil; syncTaskID = nil; isSyncing = false
            state = DiskState(); rounds = []; attempts = []; offlineSets = []; conflicts = []; pendingCount = 0; checkpointRevision += 1
        }
        let url = directory.appendingPathComponent(StudyProgressDocument.key("account", uid) + ".json")
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    func conflictTitle(_ document: StudyProgressDocument) -> String {
        if let data = state.documents[document.id]?.payload {
            if document.kind == "round", let round = try? JSONDecoder().decode(SavedStudyRound.self, from: data) { return round.test.title }
            if document.kind == "set", let set = try? JSONDecoder().decode(ImportedStudySet.self, from: data) { return set.title }
        }
        return document.kind == "checkpoint" ? "Flashcard session" : "Study progress"
    }

    func conflictSummary(_ document: StudyProgressDocument, device: Bool) -> String {
        let value = device ? state.documents[document.id] : document
        guard let data = value?.payload else { return "Removed from the study shelf" }
        if document.kind == "round", let round = try? JSONDecoder().decode(SavedStudyRound.self, from: data) {
            return "\(round.session.answeredCount) of \(round.session.questions.count) answered" + (round.session.isSubmitted ? " · submitted" : " · in progress")
        }
        if document.kind == "set", let set = try? JSONDecoder().decode(ImportedStudySet.self, from: data) { return "\(set.questions.count) questions · \(set.flashcards.count) cards" }
        return "Saved practice state"
    }

    @discardableResult func resolveConflict(id: String, useDeviceVersion: Bool) -> Bool {
        guard activeUserID == userID(), let remote = state.conflicts[id], var local = state.documents[id] else { return false }
        let previous = state
        if useDeviceVersion {
            local.serverRevision = remote.version; local.mutationID = UUID()
            state.documents[id] = local; state.pending.insert(id)
        } else {
            state.documents[id] = remote; state.pending.remove(id)
        }
        state.conflicts.removeValue(forKey: id)
        guard persist() else { state = previous; return false }
        errorMessage = nil; publish(); requestSync()
        return true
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
              (0...1_000_000_000).contains(record.version), ["round", "attempt", "set", "checkpoint"].contains(record.kind), record.updatedAt.timeIntervalSince1970.isFinite else { return false }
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
