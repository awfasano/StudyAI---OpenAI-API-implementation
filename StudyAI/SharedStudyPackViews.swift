import SwiftUI

@MainActor struct SharedStudyPacksView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var store: SharedStudyPackStore
    @State private var draft: SharedPackDraft?
    init(libraryID: String, courseID: String) {
        _store = StateObject(wrappedValue: SharedStudyPackStore(libraryID: libraryID, courseID: courseID))
    }
    init(store: SharedStudyPackStore) { _store = StateObject(wrappedValue: store) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Made by your class.").font(.system(.largeTitle, design: .rounded).bold())
                Text("Share a named pack of notes, flashcards, and practice questions. Members contribute their own packs; the contributor and library owner can edit them.").foregroundColor(.secondary)
                Button { draft = SharedPackDraft() } label: { Label("Contribute a study pack", systemImage: "plus.rectangle.on.folder").frame(maxWidth: .infinity) }
                    .buttonStyle(AIcademyFilledButtonStyle()).disabled(store.isBusy || !store.isSignedIn).accessibilityIdentifier("packs.create")
                if store.isBusy { ProgressView("Loading class packs…") }
                if let error = store.errorMessage { Text(error).foregroundColor(.red).accessibilityIdentifier("packs.error") }
                if store.packs.isEmpty && !store.isBusy && store.errorMessage == nil {
                    Text("No packs yet. Start with a clear set of notes, or share a generated study set after reviewing it.").padding(20).background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                }
                ForEach(store.packs) { pack in
                    NavigationLink {
                        SharedStudyPackDetailView(store: store, packID: pack.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(pack.title).font(.headline)
                            Text("\(pack.cardCount) cards · \(pack.questionCount) questions · Version \(pack.version)").font(.caption)
                            if pack.reportCount > 0 { Label("\(pack.reportCount) items of feedback to review", systemImage: "flag").font(.caption) }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(20).background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                    }.buttonStyle(.plain).accessibilityIdentifier("packs.open.\(pack.id)")
                }
                Button("Refresh packs") { Task { await store.refresh() } }.disabled(store.isBusy).frame(minHeight: 44)
            }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.background(AIcademySwiftUIBackground()).navigationTitle("Class study packs").navigationBarTitleDisplayMode(.inline)
            .task { await store.refresh() }
            .sheet(item: $draft, onDismiss: { Task { await store.refresh() } }) { SharedStudyPackEditor(store: store, draft: $0) }
            .onChange(of: store.accountRevision) { _ in draft = nil; dismiss() }
    }
}

/// Parent result screens present this sheet only after an explicit Share tap.
/// Students review exactly which generated content will be contributed.
@MainActor struct SharedStudyPackImportView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var libraries = SharedLibraryStore()
    @State private var content: SharedPackContent
    private let sourceCourseID: String?
    init(studySet: ImportedStudySet) {
        _content = State(initialValue: SharedPackContent(studySet: studySet))
        sourceCourseID = studySet.selection.courseID
    }
    var body: some View {
        NavigationView {
            List {
                Section {
                    Text("Choose a class library, then review and publish the pack. Only the generated notes, cards, and questions shown in the editor are shared. Original pictures, source notes, and chats stay private.")
                }
                if !libraries.isSignedIn { Text("Sign in and join a class library before sharing a pack.") }
                if libraries.isBusy { ProgressView("Loading your libraries…") }
                if let error = libraries.errorMessage { Text(error).foregroundColor(.red) }
                ForEach(libraries.libraries.filter { sourceCourseID == nil || $0.courseID == sourceCourseID }) { library in
                    NavigationLink {
                        SharedStudyPackPublishDestination(library: library, content: content)
                    } label: {
                        VStack(alignment: .leading) { Text(library.title); Text(library.courseTitle).font(.caption).foregroundColor(.secondary) }
                    }
                }
                if !libraries.isBusy && libraries.libraries.filter({ sourceCourseID == nil || $0.courseID == sourceCourseID }).isEmpty {
                    Text("No matching class library yet. Create or join one in Library → Classmates, then return here.")
                }
            }.navigationTitle("Share a study pack").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }.navigationViewStyle(.stack)
            .task { if libraries.isSignedIn { await libraries.refresh() } }
            .onChange(of: libraries.accountRevision) { _ in content = SharedPackContent(); dismiss() }
    }
}

@MainActor private struct SharedStudyPackPublishDestination: View {
    @StateObject private var store: SharedStudyPackStore
    private let draft: SharedPackDraft
    init(library: SharedStudyLibrary, content: SharedPackContent) {
        _store = StateObject(wrappedValue: SharedStudyPackStore(libraryID: library.id, courseID: library.courseID))
        var value = SharedPackDraft(); value.content = content; draft = value
    }
    var body: some View { SharedStudyPackEditor(store: store, draft: draft) }
}

@MainActor private struct SharedStudyPackDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: SharedStudyPackStore
    let packID: String
    @State private var editing: SharedPackDraft?
    @State private var reporting = false
    @State private var resolving: SharedPackReport?
    @State private var practice: PracticeDeckRoute?
    @State private var quiz: APPracticeTest?
    @State private var deleting = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if store.isBusy { ProgressView("Syncing pack…") }
                if let error = store.errorMessage { Text(error).foregroundColor(.red) }
                if let pack = store.pack {
                    Text(pack.content.title).font(.system(.largeTitle, design: .rounded).bold())
                    Text("Classmate material · Version \(pack.version)").font(.caption).foregroundColor(.secondary)
                    Text("Check explanations against your course materials. Feedback goes to the contributor and library owner.").font(.footnote)
                    if !pack.practiceCards.isEmpty {
                        Button { practice = PracticeDeckRoute(title: pack.content.title, subtitle: "Class study pack", cards: pack.practiceCards) } label: {
                            Label("Practice \(pack.practiceCards.count) flashcards", systemImage: "rectangle.stack").frame(maxWidth: .infinity)
                        }.buttonStyle(AIcademyFilledButtonStyle()).disabled(store.isBusy)
                    }
                    if !pack.content.questions.isEmpty {
                        Button { quiz = pack.practiceTest(courseID: store.courseID) } label: {
                            Label("Take \(pack.content.questions.count)-question quiz", systemImage: "checklist").frame(maxWidth: .infinity)
                        }.buttonStyle(AIcademyOutlineButtonStyle()).disabled(store.isBusy)
                    }
                    if !pack.content.notes.isEmpty { Text(pack.content.notes).textSelection(.enabled) }
                    ForEach(pack.content.cards) { card in
                        DisclosureGroup(card.question) { Text(card.answer).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8) }
                            .padding(16).background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                    }
                    ForEach(Array(pack.content.questions.enumerated()), id: \.element.id) { index, question in
                        DisclosureGroup("Question \(index + 1): \(question.prompt)") {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(question.options.indices, id: \.self) { i in Text("\(["A", "B", "C", "D"][i]). \(question.options[i])") }
                                Text("Correct answer: \(["A", "B", "C", "D"][question.correctOptionIndex])").bold()
                                Text(question.explanation)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                        }.padding(16).background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                    }
                    Button { reporting = true } label: { Label("Flag confusing or incorrect content", systemImage: "flag").frame(minHeight: 44) }.disabled(store.isBusy).accessibilityIdentifier("packs.report")
                    if pack.reportCount > 0 { Text("\(pack.reportCount) open feedback reports. Report details are visible only to their author and the people who can edit this pack.").font(.footnote).foregroundColor(.secondary) }
                    ForEach(pack.reports) { report in
                        VStack(alignment: .leading, spacing: 8) {
                            Text("\(report.reason.capitalized) · \(report.status) · Reported on v\(report.version)").font(.caption.bold())
                            Text(pack.reportTargetLabel(report.targetID)).font(.footnote.bold())
                            Text(report.detail)
                            if !report.resolution.isEmpty { Text("Resolution: \(report.resolution)").font(.footnote) }
                            if report.canResolve && report.status == "open" { Button("Record a resolution") { resolving = report }.disabled(store.isBusy) }
                        }.padding(16).background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
                    }
                    if pack.canEdit {
                        Button("Edit pack") { editing = SharedPackDraft(pack: pack) }.disabled(store.isBusy).frame(minHeight: 44).accessibilityIdentifier("packs.edit")
                        Button("Delete pack", role: .destructive) { deleting = true }.disabled(store.isBusy).frame(minHeight: 44)
                    }
                }
                Button("Refresh pack") { Task { await store.open(packID) } }.disabled(store.isBusy).frame(minHeight: 44)
            }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.background(AIcademySwiftUIBackground()).navigationTitle("Study pack").navigationBarTitleDisplayMode(.inline)
            .task { await store.open(packID) }
            .sheet(item: $editing) { SharedStudyPackEditor(store: store, draft: $0) }
            .sheet(isPresented: $reporting) { if let pack = store.pack { SharedPackFeedbackView(store: store, pack: pack) } }
            .sheet(item: $resolving) { report in if let pack = store.pack { SharedPackFeedbackView(store: store, pack: pack, resolutionFor: report) } }
            .sheet(item: $practice) { StudyPracticeSessionView(cards: $0.cards, title: $0.title, subtitle: $0.subtitle) }
            .sheet(item: $quiz) { APPracticeTestView(test: $0, sourceNotice: "Contributed by classmates. Check explanations against your course materials.") }
            .alert("Delete this pack for everyone?", isPresented: $deleting) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) { if let pack = store.pack { Task { if await store.remove(pack) { dismiss() } } } }
            }
            .onChange(of: store.accountRevision) { _ in
                editing = nil; reporting = false; resolving = nil; practice = nil; quiz = nil; deleting = false; dismiss()
            }
    }
}

#if DEBUG
@MainActor struct SharedStudyPacksPreviewView: View {
    @StateObject private var store: SharedStudyPackStore
    init() {
        _store = StateObject(wrappedValue: SharedStudyPackStore(libraryID: String(repeating: "a", count: 32), courseID: "ap-biology",
            client: PreviewSharedPackClient(), userID: { "local-pack-preview" }, observeAuth: false))
    }
    var body: some View {
        NavigationView { SharedStudyPacksView(store: store) }
            .navigationViewStyle(.stack)
            .safeAreaInset(edge: .bottom) { Text("Local preview · no cloud writes").font(.caption).padding(8).frame(maxWidth: .infinity).background(Color.white) }
    }
}

@MainActor private final class PreviewSharedPackClient: SharedLibraryCalling {
    private var packs: [String: [String: Any]] = [:]
    init() {
        var content = SharedPackContent()
        content.title = "Cell transport crew pack"
        content.notes = "Class notes: a selectively permeable membrane controls which substances can pass. This is a local preview."
        content.cards = [SharedPackCard(question: "What does selectively permeable mean?", answer: "Some substances cross more readily than others.")]
        content.questions = [SharedPackQuestion(prompt: "What most directly controls entry into a cell?", options: ["Its membrane", "The page title", "A ruler", "A clock"], correctOptionIndex: 0, explanation: "The cell membrane regulates transport.")]
        let id = "11111111-1111-4111-8111-111111111111"
        packs[id] = row(id: id, content: try! content.payload(), version: 1)
    }
    private func row(id: String, content: [String: Any], version: Int) -> [String: Any] {
        ["id": id, "title": content["title"] ?? "Pack", "content": content, "version": version,
         "cardCount": (content["cards"] as? [Any])?.count ?? 0, "questionCount": (content["questions"] as? [Any])?.count ?? 0,
         "canEdit": true, "reportCount": 0, "reports": [[String: Any]](), "updatedAt": 1_800_000_000_000.0]
    }
    func call(_ name: String, data: [String: Any]) async throws -> Any {
        let id = data["packID"] as? String ?? ""
        switch name {
        case "sharedPackList": return ["packs": Array(packs.values)]
        case "sharedPackGet":
            guard let pack = packs[id] else { throw SharedPackError.invalidResponse }; return ["pack": pack]
        case "sharedPackSave":
            guard let content = data["content"] as? [String: Any] else { throw SharedPackError.invalidContent }
            let version = (packs[id]?["version"] as? Int ?? 0) + 1
            var pack = row(id: id, content: content, version: version)
            pack["reports"] = packs[id]?["reports"] ?? [[String: Any]]()
            pack["reportCount"] = packs[id]?["reportCount"] ?? 0
            packs[id] = pack; return ["pack": pack]
        case "sharedPackDelete": packs.removeValue(forKey: id); return ["deleted": true]
        case "sharedPackReport":
            guard var pack = packs[id] else { throw SharedPackError.invalidResponse }
            let report: [String: Any] = ["id": String(repeating: "b", count: 64), "targetID": data["targetID"] ?? "pack", "reason": data["reason"] ?? "confusing",
                "detail": data["detail"] ?? "", "status": "open", "version": pack["version"] ?? 1, "resolution": "", "canResolve": true]
            pack["reports"] = [report]; pack["reportCount"] = 1; packs[id] = pack; return ["pack": pack]
        case "sharedPackResolve":
            guard var pack = packs[id], var reports = pack["reports"] as? [[String: Any]], !reports.isEmpty else { throw SharedPackError.invalidResponse }
            reports[0]["status"] = "resolved"; reports[0]["resolution"] = data["resolution"] ?? ""
            pack["reports"] = reports; pack["reportCount"] = 0; packs[id] = pack; return ["pack": pack]
        default: throw SharedPackError.invalidResponse
        }
    }
}
#endif

@MainActor private struct SharedStudyPackEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: SharedStudyPackStore
    @State var draft: SharedPackDraft
    @State private var published = false
    @State private var confirmDiscard = false
    @FocusState private var focusedField: String?
    private var valid: Bool { (try? draft.content.validate()) != nil }
    var body: some View {
        NavigationView {
            Form {
                if published {
                    Section { Label("Shared with your class library", systemImage: "checkmark.circle.fill"); Button("Done") { dismiss() } }
                } else {
                    Section(header: Text("Name and notes")) {
                        TextField("Pack title · up to 120 characters", text: $draft.content.title).focused($focusedField, equals: "title").accessibilityIdentifier("packs.title")
                        TextEditor(text: $draft.content.notes).focused($focusedField, equals: "notes").frame(minHeight: 150).accessibilityLabel("Pack notes").accessibilityIdentifier("packs.notes")
                        Text("\(draft.content.notes.unicodeScalars.count)/12,000 note characters").font(.caption)
                    }
                    ForEach($draft.content.cards) { $card in
                        Section(header: Text("Flashcard")) {
                            TextField("Question · up to 700 characters", text: $card.question).focused($focusedField, equals: "card-question-\(card.id)")
                            TextEditor(text: $card.answer).focused($focusedField, equals: "card-answer-\(card.id)").frame(minHeight: 85).accessibilityLabel("Card answer")
                            Button("Remove card", role: .destructive) { draft.content.cards.removeAll { $0.id == card.id } }
                        }
                    }
                    Section { Button("Add flashcard · \(draft.content.cards.count)/50") { draft.content.cards.append(SharedPackCard()) }.disabled(draft.content.cards.count >= 50) }
                    ForEach($draft.content.questions) { $question in
                        Section(header: Text("Quiz question")) {
                            TextField("Question prompt", text: $question.prompt).focused($focusedField, equals: "question-\(question.id)")
                            ForEach(0..<4, id: \.self) { index in
                                TextField("Option \(["A", "B", "C", "D"][index])", text: $question.options[index])
                                    .focused($focusedField, equals: "option-\(question.id)-\(index)")
                            }
                            Picker("Correct answer", selection: $question.correctOptionIndex) { ForEach(0..<4, id: \.self) { Text(["A", "B", "C", "D"][$0]).tag($0) } }
                            TextEditor(text: $question.explanation).focused($focusedField, equals: "explanation-\(question.id)").frame(minHeight: 80).accessibilityLabel("Question explanation")
                            Button("Remove question", role: .destructive) { draft.content.questions.removeAll { $0.id == question.id } }
                        }
                    }
                    Section { Button("Add quiz question · \(draft.content.questions.count)/20") { draft.content.questions.append(SharedPackQuestion()) }.disabled(draft.content.questions.count >= 20) }
                    Section {
                        Text("Only the content in this editor will be shared with library members. The contributor and library owner can update or remove this pack. Use your own words and check answers before publishing.").font(.footnote)
                        if !valid { Text("Fill every added card and question, or remove unfinished items. Each quiz question needs four different options and an explanation.").font(.caption).foregroundColor(.secondary) }
                    }
                }
                if let error = store.errorMessage { Section { Text(error).foregroundColor(.red).textSelection(.enabled) } }
                if !published {
                    Section {
                        Button { focusedField = nil; Task { if await store.save(draft) { published = true } } } label: { HStack { Text(draft.expectedVersion == 0 ? "Publish to class library" : "Save pack changes"); Spacer(); if store.isBusy { ProgressView() } } }
                            .disabled(!valid || store.isBusy).accessibilityIdentifier("packs.publish")
                    }
                }
            }.disabled(store.isBusy).navigationTitle(published ? "Pack shared" : "Review study pack").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(published ? "Done" : "Cancel") { focusedField = nil; if published { dismiss() } else { confirmDiscard = true } }.disabled(store.isBusy) }
                    ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done typing") { focusedField = nil }.accessibilityIdentifier("packs.doneTyping") }
                }
        }.navigationViewStyle(.stack).interactiveDismissDisabled(!published)
            .onAppear { store.errorMessage = nil }
            .onChange(of: draft.content) { _ in if !store.isBusy { draft.requestID = UUID().uuidString.lowercased() } }
            .onChange(of: store.accountRevision) { _ in draft = SharedPackDraft(); dismiss() }
            .alert("Discard these pack edits?", isPresented: $confirmDiscard) {
                Button("Keep editing", role: .cancel) {}
                Button("Discard", role: .destructive) { dismiss() }
            }
    }
}

@MainActor private struct SharedPackFeedbackView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: SharedStudyPackStore
    let pack: SharedStudyPack
    var resolutionFor: SharedPackReport? = nil
    @State private var targetID = "pack"
    @State private var reason = "confusing"
    @State private var detail = ""
    @State private var requestID = UUID().uuidString.lowercased()
    @FocusState private var detailFocused: Bool
    var body: some View {
        NavigationView {
            Form {
                if resolutionFor == nil {
                    Picker("Content", selection: $targetID) {
                        Text("Pack notes or overall content").tag("pack")
                        ForEach(Array(pack.content.cards.enumerated()), id: \.element.id) { i, card in Text("Card \(i + 1): \(card.question)").tag(card.id) }
                        ForEach(Array(pack.content.questions.enumerated()), id: \.element.id) { i, question in Text("Question \(i + 1): \(question.prompt)").tag(question.id) }
                    }
                    Picker("Reason", selection: $reason) { Text("Confusing").tag("confusing"); Text("Incorrect").tag("incorrect"); Text("Other").tag("other") }
                    Text("One current report per person per pack. Sending again updates your previous feedback. Only you, the contributor, and the library owner can read the details.").font(.footnote)
                } else {
                    if let report = resolutionFor { Text(pack.reportTargetLabel(report.targetID)).font(.headline); Text(report.detail) }
                    Text("Describe the correction or clarification. Resolving a report does not edit the study content; edit the pack first when needed.").font(.footnote)
                }
                TextEditor(text: $detail).focused($detailFocused).frame(minHeight: 150).accessibilityLabel(resolutionFor == nil ? "Explain the issue" : "Explain the resolution").accessibilityIdentifier("packs.feedbackText")
                Text("\(detail.unicodeScalars.count)/500 characters").font(.caption)
                if let error = store.errorMessage { Text(error).foregroundColor(.red) }
                Button(resolutionFor == nil ? "Send feedback" : "Mark resolved") {
                    detailFocused = false
                    Task {
                        let success: Bool
                        if let report = resolutionFor { success = await store.resolve(pack: pack, reportID: report.id, resolution: detail) }
                        else { success = await store.report(pack: pack, targetID: targetID, reason: reason, detail: detail, requestID: requestID) }
                        if success { dismiss() }
                    }
                }.disabled(detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || detail.unicodeScalars.count > 500 || store.isBusy).accessibilityIdentifier("packs.sendFeedback")
            }.disabled(store.isBusy).navigationTitle(resolutionFor == nil ? "Flag content" : "Resolve feedback").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { detailFocused = false; dismiss() }.disabled(store.isBusy) }
                    ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done typing") { detailFocused = false }.accessibilityIdentifier("packs.doneTyping") }
                }
        }.navigationViewStyle(.stack).interactiveDismissDisabled(store.isBusy)
            .onAppear { store.errorMessage = nil }
            .onChange(of: detail) { _ in requestID = UUID().uuidString.lowercased() }
            .onChange(of: targetID) { _ in requestID = UUID().uuidString.lowercased() }
            .onChange(of: reason) { _ in requestID = UUID().uuidString.lowercased() }
            .onChange(of: store.accountRevision) { _ in detail = ""; dismiss() }
    }
}
