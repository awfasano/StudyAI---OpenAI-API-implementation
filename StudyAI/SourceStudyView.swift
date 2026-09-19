import SwiftUI
import UniformTypeIdentifiers

@MainActor struct SourceStudyView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var store: SourceStudyStore
    @State private var showingResult = false
    @State private var showingPhotos = false
    @State private var showingFiles = false
    @State private var showingSignIn = false
    @State private var confirmClose = false
    @State private var isImporting = false
    @State private var importError: String?
    @State private var importRevision = UUID()
    private enum InputField: Hashable { case notes, title }
    @FocusState private var focusedField: InputField?
    private let onClose: (() -> Void)?

    init(selection: SourceStudySelection, onClose: (() -> Void)? = nil) {
        _store = StateObject(wrappedValue: SourceStudyStore(selection: selection))
        self.onClose = onClose
    }

    #if DEBUG
    init(previewSelection: SourceStudySelection) {
        _store = StateObject(wrappedValue: SourceStudyStore.preview(selection: previewSelection))
        self.onClose = nil
    }
    #endif

    private var isBusy: Bool { store.isGenerating || store.isSaving || isImporting }
    private var hasDraft: Bool { !store.draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !store.draft.images.isEmpty }
    private var validDraft: Bool {
        hasDraft && store.draft.text.count <= 12_000 && store.draft.text.utf8.count <= 48_000
        && store.draft.title.count <= 120 && store.draft.images.count <= 3
        && SourceStudyLimits.questionCountOptions.contains(store.draft.questionCount)
    }
    private var needsCloseConfirmation: Bool {
        store.isGenerating || (store.result != nil && !store.isSaved)
        || (hasDraft && (store.result == nil || store.draft != store.resultSourceDraft))
    }

    var body: some View {
        NavigationView {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        Color.clear.frame(height: 1).id("source-top")
                        if store.isPreview {
                            Label("Local preview · no AI calls or cloud saves", systemImage: "hammer")
                                .font(.caption.weight(.semibold)).foregroundColor(.secondary)
                        }
                        if showingResult, let result = store.result {
                            SourceStudyResultContent(studySet: result, isSaved: store.isSaved, isSaving: store.isSaving, saveError: store.saveError, saveAction: { Task { await store.save() } })
                            Button("Edit source or create another set") { showingResult = false; reader.scrollTo("source-top", anchor: .top) }
                                .frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("source.edit")
                        } else {
                            sourceForm
                        }
                    }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
                }.background(AIcademySwiftUIBackground())
                    .onChange(of: store.result?.id) { id in
                        if id != nil { showingResult = true; reader.scrollTo("source-top", anchor: .top) }
                    }
            }
            .navigationTitle(showingResult ? "Your study set" : "Bring your notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { if needsCloseConfirmation { confirmClose = true } else { close() } }
                        .accessibilityIdentifier("source.close")
                }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done typing") { focusedField = nil } }
            }
        }.navigationViewStyle(.stack)
            .foregroundColor(Color(uiColor: AIcademyTheme.ink)).tint(Color(uiColor: AIcademyTheme.cyan))
            .interactiveDismissDisabled(needsCloseConfirmation || isImporting || store.isSaving)
            .alert("Leave this study set?", isPresented: $confirmClose) {
                Button("Keep studying", role: .cancel) {}
                Button("Leave", role: .destructive) { close() }
            } message: {
                Text(store.isGenerating ? "Creation may finish after you leave. Your unsaved source and result will not be kept on this screen." : "Your unsaved source and study set will be cleared when you leave.")
            }
            .sheet(isPresented: $showingPhotos, onDismiss: { isImporting = false; importRevision = UUID() }) {
                let revision = importRevision
                StudySourcePhotoPicker(selectionLimit: 3 - store.draft.images.count) { result in
                    guard revision == importRevision else { return }
                    switch result {
                    case .success(let images):
                        if store.draft.images.count + images.count <= 3 { store.draft.images.append(contentsOf: images) }
                        else { importError = "Use up to three pictures in one study set." }
                    case .failure(let error): importError = error.localizedDescription
                    }
                    isImporting = false
                    showingPhotos = false
                }
            }
            .fileImporter(isPresented: $showingFiles, allowedContentTypes: [.image, .plainText], allowsMultipleSelection: false) { [revision = importRevision] selection in
                importFile(selection, revision: revision)
            }
            .sheet(isPresented: $showingSignIn) {
                NavigationView {
                    AIcademyLoginView().environmentObject(AIcademyAppSession.shared)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showingSignIn = false } } }
                }.navigationViewStyle(.stack)
            }
            .onChange(of: store.accountRevision) { _ in
                importRevision = UUID(); isImporting = false; importError = nil
                showingPhotos = false; showingFiles = false; showingResult = false
                close()
            }
    }

    private var sourceForm: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .center, spacing: 14) {
                Text("Your notes.\nYour next “got it.”")
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                AIcademyCarlisleMark(size: 66)
            }
            Text("Turn photos, screenshots, or text into a study guide, five flashcards, and a quiz you can size to your study session.")
                .font(.subheadline).foregroundColor(.secondary)
            Label(store.selection.title, systemImage: "book.closed.fill")
                .font(.subheadline.weight(.bold)).padding(12)
                .background(Color(uiColor: AIcademyTheme.cyan).opacity(0.1), in: Capsule())

            VStack(alignment: .leading, spacing: 14) {
                Text("1. Bring the material").font(.system(.title3, design: .rounded).weight(.bold))
                Button {
                    focusedField = nil; importError = nil; importRevision = UUID()
                    isImporting = true; showingPhotos = true
                } label: { Label("Choose photos · \(store.draft.images.count)/3", systemImage: "photo.on.rectangle.angled").frame(maxWidth: .infinity) }
                    .buttonStyle(AIcademyOutlineButtonStyle()).disabled(isBusy || store.draft.images.count >= 3)
                    .accessibilityIdentifier("source.photos")
                Button { focusedField = nil; importError = nil; importRevision = UUID(); showingFiles = true } label: {
                    Label("Import a picture or text file", systemImage: "doc.badge.plus").frame(maxWidth: .infinity, minHeight: 44)
                }.font(.subheadline.weight(.semibold)).disabled(isBusy).accessibilityIdentifier("source.file")
                if !store.draft.images.isEmpty {
                    ForEach(store.draft.images) { image in
                        VStack(alignment: .leading, spacing: 10) {
                            if let preview = UIImage(data: image.jpegData) {
                                Image(uiImage: preview).resizable().scaledToFit().frame(maxWidth: .infinity).frame(height: 145)
                                    .accessibilityLabel("Attached picture preview")
                            }
                            HStack {
                                Text(image.displayName).font(.caption).lineLimit(1)
                                Spacer()
                                Button("Remove", role: .destructive) { store.draft.images.removeAll { $0.id == image.id } }
                                    .font(.subheadline.weight(.semibold)).frame(minHeight: 44).disabled(isBusy)
                                    .accessibilityLabel("Remove picture").accessibilityIdentifier("source.removeImage")
                            }
                        }.padding(12).background(Color(uiColor: AIcademyTheme.softSurface), in: RoundedRectangle(cornerRadius: 18))
                    }
                }
                if isImporting { ProgressView("Getting your material ready…").font(.subheadline) }
                if let importError { Text(importError).font(.subheadline).foregroundColor(Color(uiColor: AIcademyTheme.magenta)).accessibilityIdentifier("source.importError") }
                Text("Or paste your notes here").font(.subheadline.weight(.semibold))
                TextEditor(text: $store.draft.text).frame(minHeight: 155).padding(8)
                    .background(Color(uiColor: AIcademyTheme.softSurface), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(uiColor: AIcademyTheme.border)))
                    .focused($focusedField, equals: .notes).disabled(isBusy)
                    .accessibilityLabel("Source notes").accessibilityIdentifier("source.text")
                HStack {
                    Text("\(store.draft.text.count) / 12,000 characters").font(.caption).foregroundColor(store.draft.text.count > 12_000 ? .red : .secondary)
                    Spacer()
                    if !store.draft.text.isEmpty { Button("Clear text") { store.draft.text = "" }.font(.caption).disabled(isBusy) }
                }
                if store.draft.text.count > 12_000 || store.draft.text.utf8.count > 48_000 {
                    Text("These notes are too long for one set. Use a shorter section to continue.").font(.caption).foregroundColor(.red)
                }
            }.padding(20).background(Color.white, in: RoundedRectangle(cornerRadius: 24))

            VStack(alignment: .leading, spacing: 14) {
                Text("2. Make it study-ready").font(.system(.title3, design: .rounded).weight(.bold))
                Text("Quiz questions").font(.subheadline.weight(.semibold))
                HStack(spacing: 8) {
                    ForEach(SourceStudyLimits.questionCountOptions, id: \.self) { count in
                        Button {
                            focusedField = nil
                            store.draft.questionCount = count
                        } label: {
                            Text("\(count)").font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                                .foregroundColor(store.draft.questionCount == count ? .white : Color(uiColor: AIcademyTheme.ink))
                                .background(store.draft.questionCount == count ? Color(uiColor: AIcademyTheme.cyan) : Color(uiColor: AIcademyTheme.softSurface), in: RoundedRectangle(cornerRadius: 14))
                        }.buttonStyle(.plain).disabled(isBusy)
                            .accessibilityLabel("\(count) quiz questions")
                            .accessibilityAddTraits(store.draft.questionCount == count ? [.isSelected] : [])
                            .accessibilityIdentifier("source.questionCount.\(count)")
                    }
                }
                Text("Includes a study guide, 5 flashcards, and \(store.draft.questionCount) quiz questions. Larger quizzes work best with detailed notes.")
                    .font(.caption).foregroundColor(.secondary).accessibilityIdentifier("source.selectionSummary")
                TextField("Title or focus · optional", text: $store.draft.title)
                    .padding(14).background(Color(uiColor: AIcademyTheme.softSurface), in: RoundedRectangle(cornerRadius: 14))
                    .disabled(isBusy).focused($focusedField, equals: .title).submitLabel(.done).onSubmit { focusedField = nil }
                    .accessibilityIdentifier("source.title")
                if store.draft.title.count > 120 { Text("Keep the title under 120 characters.").font(.caption).foregroundColor(.red) }
                if let error = store.errorMessage {
                    Text(error).font(.subheadline).foregroundColor(Color(uiColor: AIcademyTheme.magenta)).accessibilityIdentifier("source.error")
                }
                if !store.isSignedIn {
                    Text("Sign in to create and save a study set.").font(.subheadline).foregroundColor(.secondary)
                    Button("Sign in") { showingSignIn = true }.buttonStyle(AIcademyOutlineButtonStyle()).accessibilityIdentifier("source.signIn")
                }
                Button {
                    focusedField = nil; importError = nil
                    Task { await store.generate() }
                } label: {
                    HStack { if store.isGenerating { ProgressView().tint(.white) }; Text(store.isGenerating ? "Building your study set…" : "Create my study set"); Spacer(); Image(systemName: "sparkles") }
                }.buttonStyle(AIcademyFilledButtonStyle())
                    .disabled(!validDraft || isBusy || store.isRecordingUsage || !store.isSignedIn).accessibilityIdentifier("source.generate")
                if store.isRecordingUsage { Text("Finishing up… You can save and study your set while we get ready for the next one.").font(.caption).foregroundColor(.secondary) }
                Text("Your selected pictures and text are sent to AI when you create. Saving keeps the generated study set in My work, without the original pictures.")
                    .font(.caption).foregroundColor(.secondary)
                if store.result != nil {
                    Button("Return to my study set") { showingResult = true }.frame(minHeight: 44).disabled(store.isGenerating)
                }
            }.padding(20).background(Color.white, in: RoundedRectangle(cornerRadius: 24))
        }
    }

    private func close() {
        importRevision = UUID()
        store.cancelPending()
        if let onClose { onClose() } else { dismiss() }
    }

    private enum ImportedFile { case image(StudySourceImage), text(String) }
    private func importFile(_ selection: Result<[URL], Error>, revision: UUID) {
        guard revision == importRevision else { return }
        let url: URL
        do { guard let first = try selection.get().first else { return }; url = first }
        catch { importError = error.localizedDescription; return }
        isImporting = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<ImportedFile, Error> in
                Result {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let type = try url.resourceValues(forKeys: [.contentTypeKey]).contentType
                    if type?.conforms(to: .image) == true { return .image(try StudySourceImageEncoder.prepare(url: url)) }
                    return .text(try SourceTextImporter.read(url: url))
                }
            }.value
            guard revision == importRevision else { return }
            isImporting = false
            switch result {
            case .success(.image(let image)):
                if store.draft.images.count < 3 { store.draft.images.append(image) }
                else { importError = "Use up to three pictures. Remove one before adding another." }
            case .success(.text(let text)):
                let combined = store.draft.text.isEmpty ? text : store.draft.text + "\n\n" + text
                guard combined.count <= 12_000, combined.utf8.count <= 48_000 else {
                    importError = "Adding this file would exceed the note limit. Shorten the existing text and try again."
                    return
                }
                store.draft.text = combined
            case .failure(let error): importError = error.localizedDescription
            }
        }
    }
}

#if DEBUG
/// Exercises the real storyboard/history renderer using a local saved document.
@MainActor struct SourceStudySavedPreview: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UINavigationController {
        let set = ImportedStudySet.preview(selection: SourceStudySelection(subject: "Science", field: "Biology", courseID: "ap-biology"), questionCount: 5)
        let controller = UIStoryboard(name: "Main", bundle: nil).instantiateViewController(withIdentifier: "historyDocumentVC") as! DocumentViewController
        controller.docInformation = docInfo(data: ["text": try! set.encodedDocument(), "docType": "sourceStudySet", "questionTopic": set.title, "field": "Biology"], key: set.id.uuidString, subjecID: "Science")
        controller.title = "Saved study set · preview"
        return UINavigationController(rootViewController: controller)
    }
    func updateUIViewController(_ controller: UINavigationController, context: Context) {}
}
#endif

@MainActor struct SourceStudyResultContent: View {
    let studySet: ImportedStudySet
    var isSaved = true
    var isSaving = false
    var saveError: String?
    var saveAction: (() -> Void)?
    @State private var showingPractice = false
    @State private var showingQuiz = false
    @State private var chat: StudyMaterialContext?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Label("MADE FROM YOUR MATERIAL", systemImage: "sparkles").font(.caption.weight(.bold)).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
            Text(studySet.title).font(.system(.largeTitle, design: .rounded).weight(.heavy)).accessibilityIdentifier("source.resultTitle")
            Text("\(studySet.selection.title) · \(studySet.flashcards.count) flashcards · \(studySet.questions.count) quiz questions")
                .font(.subheadline).foregroundColor(.secondary).accessibilityIdentifier("source.resultCounts")
            Text("AI-created practice. Check the explanations against your original notes.").font(.footnote).foregroundColor(.secondary)
            ForEach(Array(studySet.sourceWarnings.enumerated()), id: \.offset) { _, warning in
                Label(warning, systemImage: "exclamationmark.circle").font(.subheadline).padding(14)
                    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            }
            if isSaved { Label("Saved to My work", systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold)).accessibilityIdentifier("source.saved") }
            else if let saveAction {
                Button(action: saveAction) {
                    HStack { if isSaving { ProgressView() }; Label(isSaving ? "Saving to My work…" : "Save to My work", systemImage: "bookmark").frame(maxWidth: .infinity) }
                }.buttonStyle(AIcademyOutlineButtonStyle()).disabled(isSaving).accessibilityIdentifier("source.save")
                if let saveError { Text(saveError).font(.subheadline).foregroundColor(Color(uiColor: AIcademyTheme.magenta)).accessibilityIdentifier("source.saveError") }
            }
            Button { showingPractice = true } label: { Label("Practice my flashcards", systemImage: "rectangle.stack.fill").frame(maxWidth: .infinity) }
                .buttonStyle(AIcademyFilledButtonStyle()).accessibilityIdentifier("source.practice")
            Button { showingQuiz = true } label: { Label("Take my practice quiz", systemImage: "checklist").frame(maxWidth: .infinity) }
                .buttonStyle(AIcademyOutlineButtonStyle()).accessibilityIdentifier("source.quiz")
            Button {
                chat = StudyMaterialContext(id: studySet.id.uuidString, title: studySet.title, body: studySet.studyText, sourceLabel: "\(studySet.selection.title) · AI-created study set")
            } label: { Label("Chat about this study set", systemImage: "bubble.left.and.bubble.right.fill").frame(maxWidth: .infinity, minHeight: 44) }
                .font(.headline).accessibilityIdentifier("source.chat")
            VStack(alignment: .leading, spacing: 16) {
                Text("The big picture").font(.system(.title2, design: .rounded).weight(.bold))
                Text(studySet.summary).font(.body).textSelection(.enabled)
                ForEach(Array(studySet.keyPoints.enumerated()), id: \.offset) { index, point in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(index + 1)").font(.headline).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
                        Text(point).font(.body).textSelection(.enabled)
                    }
                }
            }.padding(22).frame(maxWidth: .infinity, alignment: .leading).background(Color.white, in: RoundedRectangle(cornerRadius: 24))
            Text("Flashcards to keep handy").font(.system(.title2, design: .rounded).weight(.bold))
            ForEach(Array(studySet.flashcards.enumerated()), id: \.offset) { _, card in
                VStack(alignment: .leading, spacing: 12) {
                    Text(card.question).font(.headline)
                    DisclosureGroup("Show explanation") { Text(card.answer).font(.body).padding(.top, 8).textSelection(.enabled) }
                }.padding(20).background(Color.white, in: RoundedRectangle(cornerRadius: 22))
            }
        }
        .sheet(isPresented: $showingPractice) { StudyPracticeSessionView(cards: studySet.practiceCards, title: studySet.title, subtitle: "AI-created from your material") }
        .sheet(isPresented: $showingQuiz) {
            APPracticeTestView(test: studySet.practiceTest, sourceNotice: "AI-created from your material. Check explanations against your notes. This practice score does not predict an exam score; results stay in this session.")
        }
        .sheet(item: $chat) { MaterialChatView(context: $0) }
    }
}
