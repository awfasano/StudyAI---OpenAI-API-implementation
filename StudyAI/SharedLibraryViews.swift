import SwiftUI

struct SharedLibrariesView: View {
    @StateObject private var store = SharedLibraryStore()
    @State private var form: LibraryFormKind?

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Label("BETTER TOGETHER", systemImage: "person.2.fill")
                        .font(.system(.caption, design: .rounded).weight(.bold))
                        .foregroundColor(Color(uiColor: AIcademyTheme.cyan))
                    Text("Your study crew.")
                        .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    Text("Build a library of cards and study packs with classmates. Only people who join with your invite can open it.")
                        .font(.subheadline).foregroundColor(.secondary)
                    if store.isSignedIn {
                        HStack {
                            Button { form = .create } label: { Label("Create", systemImage: "plus") }
                                .buttonStyle(AIcademyFilledButtonStyle(fillColor: AIcademyTheme.cyan))
                                .accessibilityIdentifier("shared.create")
                            Button { form = .join } label: { Label("Join", systemImage: "person.badge.plus") }
                                .buttonStyle(AIcademyOutlineButtonStyle())
                                .accessibilityIdentifier("shared.join")
                        }.disabled(store.isBusy)
                        if store.isBusy { ProgressView("Syncing libraries…").frame(maxWidth: .infinity) }
                        if let error = store.errorMessage { LibraryErrorCard(message: error) { Task { await store.refresh() } } }
                        if store.libraries.isEmpty && !store.isBusy && store.errorMessage == nil {
                            libraryEmptyState("Start something worth sharing.", detail: "Create your first AP library, or ask a classmate for their invite code.", icon: "books.vertical")
                        }
                        ForEach(store.libraries) { library in
                            NavigationLink {
                                SharedLibraryDetailView(store: store, libraryID: library.id)
                            } label: {
                                VStack(alignment: .leading, spacing: 10) {
                                    Label(library.courseTitle, systemImage: "graduationcap.fill").font(.caption.weight(.bold))
                                    Text(library.title).font(.system(.title3, design: .rounded).weight(.bold))
                                    Text("\(library.cardCount) cards · \(library.memberCount) members\(library.isOwner ? " · Your library" : "")")
                                        .font(.caption).foregroundColor(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading).padding(20)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 24))
                            }.buttonStyle(.plain).disabled(store.isBusy)
                        }
                        Button("Refresh libraries") { Task { await store.refresh() } }
                            .frame(maxWidth: .infinity, minHeight: 44).disabled(store.isBusy)
                    } else {
                        libraryEmptyState("Bring your classmates.", detail: "Sign in to create and join shared libraries. You can explore every AP starter deck without an account.", icon: "person.crop.circle.badge.checkmark")
                    }
                }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
            }
            .background(AIcademySwiftUIBackground())
            .navigationBarHidden(true)
            .sheet(item: $form) { kind in SharedLibraryForm(store: store, kind: kind) }
        }
        .navigationViewStyle(.stack)
        .tint(Color(uiColor: AIcademyTheme.cyan))
        .foregroundColor(Color(uiColor: AIcademyTheme.ink))
        .task { if store.isSignedIn { await store.refresh() } }
        .onChange(of: store.isSignedIn) { signedIn in if signedIn { Task { await store.refresh() } } }
    }
}

private enum LibraryFormKind: String, Identifiable {
    case create, join
    var id: String { rawValue }
}

private struct SharedLibraryForm: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: SharedLibraryStore
    let kind: LibraryFormKind
    @State private var title = ""
    @State private var courseID = "ap-biology"
    @State private var code = ""
    @State private var requestID = UUID().uuidString
    private var canSubmit: Bool {
        kind == .create ? (1...80).contains(title.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count) : code.replacingOccurrences(of: "[\\s-]", with: "", options: .regularExpression).range(of: "^[A-Fa-f0-9]{20}$", options: .regularExpression) != nil
    }

    var body: some View {
        NavigationView {
            Form {
                if kind == .create {
                    Section(header: Text("Make room for your next study win")) {
                        TextField("e.g. Biology lunch crew", text: $title).accessibilityIdentifier("shared.title").disabled(store.isBusy)
                        Text("\(title.unicodeScalars.count)/80 characters").font(.caption).foregroundColor(.secondary)
                        Picker("AP course", selection: $courseID) {
                            ForEach(APStudyCatalog.courses) { Text($0.title).tag($0.id) }
                        }.disabled(store.isBusy)
                    }
                    Section { Text("You’ll get an invite code to share with classmates. Members can add cards and edit their own. As owner, you can edit or remove any card.").font(.footnote) }
                } else {
                    Section(header: Text("Got an invite?")) {
                        TextField("Invite code", text: $code)
                            .textInputAutocapitalization(.characters).autocorrectionDisabled()
                            .accessibilityIdentifier("shared.inviteCode")
                            .disabled(store.isBusy)
                        Text("Ask the library owner for their code. Joining gives you access to the cards and lets you contribute your own.").font(.footnote)
                    }
                }
                if let error = store.errorMessage { Section { Text(error).foregroundColor(.red) } }
                Section {
                    Button {
                        Task {
                            let success = kind == .create
                                ? await store.create(title: title.trimmingCharacters(in: .whitespacesAndNewlines), courseID: courseID, requestID: requestID)
                                : await store.join(code: code)
                            if success { dismiss() }
                        }
                    } label: {
                        HStack { Text(kind == .create ? "Create library" : "Join library"); Spacer(); if store.isBusy { ProgressView() } }
                    }.disabled(!canSubmit || store.isBusy).accessibilityIdentifier("shared.submit")
                }
            }
            .navigationTitle(kind == .create ? "New library" : "Join your crew")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(store.isBusy) } }
        }.navigationViewStyle(.stack).interactiveDismissDisabled(store.isBusy)
        .onAppear { store.errorMessage = nil }
        .onChange(of: title) { _ in if !store.isBusy { requestID = UUID().uuidString } }
        .onChange(of: courseID) { _ in if !store.isBusy { requestID = UUID().uuidString } }
    }
}

private struct SharedLibraryDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: SharedLibraryStore
    let libraryID: String
    @State private var editingCard: CardDraft?
    @State private var practice: PracticeDeckRoute?
    @State private var share: InviteShare?
    @State private var chat: StudyMaterialContext?
    @State private var removingCard: SharedStudyCard?
    @State private var confirmCardDeletion = false
    @State private var confirmRemoval = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if store.isBusy { ProgressView("Syncing library…").frame(maxWidth: .infinity) }
                if let error = store.errorMessage { LibraryErrorCard(message: error) { Task { await store.open(libraryID) } } }
                if let library = store.library, library.id == libraryID {
                    Text(library.courseTitle).font(.caption.weight(.bold)).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
                    Text(library.title).font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    Text("\(store.cards.count) cards · \(library.memberCount) members").font(.subheadline).foregroundColor(.secondary)
                    Button {
                        practice = PracticeDeckRoute(title: library.title, subtitle: "Classmate-created cards · review with your course materials", cards: store.cards.map(\.practiceCard))
                    } label: { Label("Practice this library", systemImage: "play.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(AIcademyFilledButtonStyle(fillColor: AIcademyTheme.cyan))
                        .disabled(store.cards.isEmpty || store.isBusy)
                    NavigationLink {
                        SharedStudyPacksView(libraryID: libraryID, courseID: library.courseID)
                    } label: { Label("Class study packs", systemImage: "books.vertical").frame(maxWidth: .infinity, minHeight: 44) }
                        .buttonStyle(AIcademyOutlineButtonStyle()).disabled(store.isBusy).accessibilityIdentifier("shared.packs")
                    Button {
                        chat = .cards(store.cards.map(\.practiceCard), title: library.title, sourceLabel: library.courseTitle + " · Classmate library")
                    } label: { Label("Chat with this material", systemImage: "bubble.left.and.bubble.right.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(AIcademyOutlineButtonStyle()).disabled(store.cards.isEmpty || store.isBusy)
                        .accessibilityIdentifier("shared.chat")
                    HStack {
                        Button { editingCard = CardDraft() } label: { Label("Add card", systemImage: "plus") }
                        Spacer()
                        if let code = library.inviteCode {
                            Button { share = InviteShare(text: "Join my \(library.courseTitle) library “\(library.title)” in AIcademy. Open Library → Classmates → Join and enter: \(code)") } label: {
                                Label("Invite", systemImage: "square.and.arrow.up")
                            }
                        }
                    }.font(.headline).frame(minHeight: 44).disabled(store.isBusy)
                    if let code = library.inviteCode {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("YOUR INVITE CODE").font(.caption.weight(.bold))
                            Text(code).font(.system(.title3, design: .monospaced).weight(.bold)).textSelection(.enabled)
                            Text("Share only with the classmates you want to join.").font(.caption)
                        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(uiColor: AIcademyTheme.cyan).opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
                    }
                    if store.cards.isEmpty { libraryEmptyState("Every great deck starts with one card.", detail: "Add an original question and a clear answer to get your crew started.", icon: "rectangle.stack.badge.plus") }
                    ForEach(store.cards) { card in
                        VStack(alignment: .leading, spacing: 12) {
                            if !card.unit.isEmpty { Text(card.unit).font(.caption.weight(.bold)).foregroundColor(.secondary) }
                            Text(card.question).font(.system(.headline, design: .rounded))
                            DisclosureGroup("Answer") { Text(card.answer).font(.body).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8) }
                            Button {
                                chat = .cards([card.practiceCard], title: library.title, sourceLabel: library.courseTitle + " · " + card.unit)
                            } label: { Label("Ask Carlisle about this", systemImage: "sparkles") }
                                .frame(minHeight: 44).disabled(store.isBusy)
                            if card.canEdit {
                                HStack {
                                    Button("Edit") { editingCard = CardDraft(card: card) }
                                    Spacer()
                                    Button("Delete", role: .destructive) { removingCard = card; confirmCardDeletion = true }
                                }.frame(minHeight: 44).disabled(store.isBusy)
                            }
                        }.padding(20).background(Color.white, in: RoundedRectangle(cornerRadius: 24))
                    }
                    Text("These cards are written by classmates. Check explanations against your teacher’s materials.").font(.footnote).foregroundColor(.secondary)
                    Button("Refresh cards") { Task { await store.open(libraryID) } }.frame(minHeight: 44).disabled(store.isBusy)
                    Button(library.isOwner ? "Delete library" : "Leave library", role: .destructive) { confirmRemoval = true }
                        .frame(minHeight: 44).disabled(store.isBusy)
                }
            }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }
        .background(AIcademySwiftUIBackground()).navigationTitle("Shared library").navigationBarTitleDisplayMode(.inline)
        .navigationBarHidden(false)
        .task { await store.open(libraryID) }
        .sheet(item: $editingCard) { draft in SharedCardEditor(store: store, libraryID: libraryID, draft: draft) }
        .sheet(item: $practice) { deck in StudyPracticeSessionView(cards: deck.cards, title: deck.title, subtitle: deck.subtitle) }
        .sheet(item: $share) { invite in LibraryShareSheet(text: invite.text) }
        .sheet(item: $chat) { MaterialChatView(context: $0) }
        .alert("Delete this card?", isPresented: $confirmCardDeletion, presenting: removingCard) { card in
            Button("Cancel", role: .cancel) { removingCard = nil }
            Button("Delete", role: .destructive) {
                Task { _ = await store.deleteCard(libraryID: libraryID, cardID: card.id, expectedVersion: card.currentVersion) }
                removingCard = nil
            }
        } message: { _ in Text("It will be removed from the library for every member.") }
        .alert(store.library?.isOwner == true ? "Delete this library?" : "Leave this library?", isPresented: $confirmRemoval) {
            Button("Cancel", role: .cancel) {}
            Button(store.library?.isOwner == true ? "Delete library" : "Leave library", role: .destructive) {
                if let library = store.library { Task { if await store.removeMembership(library) { dismiss() } } }
            }
        } message: { Text(store.library?.isOwner == true ? "All shared cards, study packs, feedback, and access for every member will be removed." : "You’ll need an invite to join again. Cards and packs you contributed stay in the library.") }
        .onChange(of: store.accountRevision) { _ in
            // These routes hold value snapshots, separate from the store's
            // cleared data. They must not survive a change of account.
            practice = nil
            chat = nil
            share = nil
            editingCard = nil
            removingCard = nil
            confirmCardDeletion = false
            confirmRemoval = false
            dismiss()
        }
    }
}

private struct CardDraft: Identifiable {
    let id: String
    var question: String
    var answer: String
    var unit: String
    let expectedVersion: Int
    var requestID = UUID().uuidString
    init(card: SharedStudyCard? = nil) {
        id = card?.id ?? UUID().uuidString
        question = card?.question ?? ""
        answer = card?.answer ?? ""
        unit = card?.unit ?? ""
        expectedVersion = card?.currentVersion ?? 0
    }
}

private struct SharedCardEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: SharedLibraryStore
    let libraryID: String
    @State var draft: CardDraft
    private var valid: Bool {
        (1...500).contains(draft.question.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count)
        && (1...2000).contains(draft.answer.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count) && draft.unit.unicodeScalars.count <= 80
    }
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Unit or topic · optional")) { TextField("e.g. Unit 2 · Cells", text: $draft.unit).disabled(store.isBusy) }
                Section(header: Text("Question · \(draft.question.unicodeScalars.count)/500")) { TextEditor(text: $draft.question).frame(minHeight: 110).accessibilityLabel("Card question").disabled(store.isBusy) }
                Section(header: Text("Answer · \(draft.answer.unicodeScalars.count)/2000")) { TextEditor(text: $draft.answer).frame(minHeight: 170).accessibilityLabel("Card answer").disabled(store.isBusy) }
                Section { Text("Write in your own words. Include reasoning or a worked step so your classmates can check their understanding.").font(.footnote) }
                if let error = store.errorMessage { Section { Text(error).foregroundColor(.red) } }
                Section {
                    Button {
                        Task {
                            if await store.saveCard(libraryID: libraryID, cardID: draft.id, question: draft.question, answer: draft.answer, unit: draft.unit, expectedVersion: draft.expectedVersion, requestID: draft.requestID) { dismiss() }
                        }
                    } label: { HStack { Text("Save card"); Spacer(); if store.isBusy { ProgressView() } } }
                        .disabled(!valid || store.isBusy)
                }
            }.navigationTitle("Study card").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(store.isBusy) } }
        }.navigationViewStyle(.stack).interactiveDismissDisabled(store.isBusy)
        .onAppear { store.errorMessage = nil }
        .onChange(of: draft.question) { _ in if !store.isBusy { draft.requestID = UUID().uuidString } }
        .onChange(of: draft.answer) { _ in if !store.isBusy { draft.requestID = UUID().uuidString } }
        .onChange(of: draft.unit) { _ in if !store.isBusy { draft.requestID = UUID().uuidString } }
    }
}

struct PracticeDeckRoute: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let cards: [StudyPracticeCard]
}

private struct InviteShare: Identifiable { let id = UUID(); let text: String }
private struct LibraryShareSheet: UIViewControllerRepresentable {
    let text: String
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [text], applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

private struct LibraryErrorCard: View {
    let message: String
    let retry: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(message, systemImage: "exclamationmark.circle").font(.subheadline)
            Button("Try again", action: retry).frame(minHeight: 44)
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
    }
}

private func libraryEmptyState(_ title: String, detail: String, icon: String) -> some View {
    VStack(alignment: .leading, spacing: 14) {
        Image(systemName: icon).font(.largeTitle).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
        Text(title).font(.system(.title2, design: .rounded).weight(.bold))
        Text(detail).font(.subheadline).foregroundColor(.secondary)
    }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 24))
}
