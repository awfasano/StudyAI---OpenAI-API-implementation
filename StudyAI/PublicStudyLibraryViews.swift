import SwiftUI

enum PublicLibraryFocus: String, CaseIterable, Identifiable {
    case all = "All packs", quizzes = "Quizzes", cards = "Flashcards"
    var id: String { rawValue }
}

/// A second source of public material; bundled starters remain available even
/// when the public service has never been reached on this device.
struct PublicStudyLibraryLink: View {
    var initialCourseID = "all"
    var focus: PublicLibraryFocus = .all
    @State private var showingLibrary = false

    var body: some View {
        Button { showingLibrary = true } label: {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: "sparkles.rectangle.stack.fill").font(.title2)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Explore AIcademy packs").font(.system(.headline, design: .rounded))
                    Text("More notes, cards, and practice. New packs arrive here.").font(.subheadline)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.up.right")
            }.padding(20)
                .background(Color(uiColor: AIcademyTheme.cyan).opacity(0.12), in: RoundedRectangle(cornerRadius: 22))
        }.buttonStyle(.plain).accessibilityIdentifier("publicLibrary.explore")
            .sheet(isPresented: $showingLibrary) {
                PublicStudyLibraryView(initialCourseID: initialCourseID, focus: focus)
            }
    }
}

@MainActor struct PublicStudyLibraryView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var store: PublicStudyLibraryStore
    @State private var courseID: String
    @State private var focus: PublicLibraryFocus
    @State private var search = ""
    @State private var openedIDs = PublicPackOpenedStore.shared.openedIDs
    @ObservedObject private var progress = StudyProgressStore.shared
    private let isPreview: Bool

    init(initialCourseID: String = "all", focus: PublicLibraryFocus = .all,
         store: PublicStudyLibraryStore? = nil, isPreview: Bool = false) {
        _store = StateObject(wrappedValue: store ?? PublicStudyLibraryStore())
        _courseID = State(initialValue: initialCourseID)
        _focus = State(initialValue: focus)
        self.isPreview = isPreview
    }

    private var filteredPacks: [PublicStudyPackSummary] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.summaries.filter { pack in
            (courseID == "all" || pack.courseID == courseID)
                && (focus != .quizzes || pack.questionCount > 0)
                && (focus != .cards || pack.cardCount > 0)
                && (query.isEmpty || pack.title.localizedCaseInsensitiveContains(query)
                    || pack.summary.localizedCaseInsensitiveContains(query)
                    || pack.courseTitle.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if isPreview { Label("Local preview · sample content", systemImage: "hammer").font(.caption).accessibilityIdentifier("publicLibrary.preview") }
                    Label("A LITTLE MORE TO TRY", systemImage: "sparkles").font(.caption.weight(.bold))
                        .foregroundColor(Color(uiColor: AIcademyTheme.cyan))
                    Text("Your next “got it.”").font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    Text("Explore original AP study packs from AIcademy. Read a little, make an attempt, and revisit what you miss.").foregroundColor(.secondary)
                    Picker("AP course", selection: $courseID) {
                        Text("All AP courses").tag("all")
                        ForEach(APStudyCatalog.courses) { Text($0.title).tag($0.id) }
                    }.pickerStyle(.menu).accessibilityIdentifier("publicLibrary.course")
                    Picker("Practice type", selection: $focus) {
                        ForEach(PublicLibraryFocus.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.menu).accessibilityIdentifier("publicLibrary.type")
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                        TextField("Find a topic", text: $search).submitLabel(.search).accessibilityIdentifier("publicLibrary.search")
                        if !search.isEmpty {
                            Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }.accessibilityLabel("Clear search")
                        }
                    }.padding(16).background(Color.white, in: RoundedRectangle(cornerRadius: 18))
                    if store.isLoading { ProgressView("Checking for new practice…").accessibilityIdentifier("publicLibrary.loading") }
                    if let message = store.errorMessage {
                        Text(message).font(.subheadline).accessibilityIdentifier("publicLibrary.error")
                    }
                    if store.isUsingCachedManifest {
                        Label("Showing the saved collection. Connect and refresh for the latest packs.", systemImage: "wifi.slash")
                            .font(.footnote).foregroundColor(.secondary)
                    }
                    if filteredPacks.isEmpty && !store.isLoading {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(store.summaries.isEmpty ? "More practice is on its way." : "Try another topic or filter.").font(.headline)
                            Text(store.summaries.isEmpty ? "New published packs will appear here. The starter tests and decks in Library are ready to use offline." : "Browse all packs or clear your search to see more material.").font(.subheadline)
                        }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 22))
                    }
                    ForEach(filteredPacks) { pack in
                        NavigationLink {
                            PublicStudyPackView(store: store, summary: pack)
                        } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(pack.courseTitle).font(.caption.weight(.bold)).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
                                Text(pack.title).font(.system(.title2, design: .rounded).weight(.bold))
                                Text(pack.summary).font(.subheadline).foregroundColor(.secondary)
                                HStack(spacing: 8) {
                                    Text(pack.contentsLabel).font(.caption.weight(.semibold))
                                    Spacer()
                                    PublicPackBadges(pack: pack, openedIDs: openedIDs, attempts: progress.attempts)
                                    Image(systemName: "arrow.right")
                                }
                                if store.isAvailableOffline(pack) {
                                    Label("Available offline", systemImage: "checkmark.circle.fill").font(.caption)
                                }
                            }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 24))
                        }.buttonStyle(.plain).disabled(store.isLoading).accessibilityIdentifier("publicLibrary.pack.\(pack.id)")
                    }
                    Button { Task { await store.refresh() } } label: {
                        Label("Refresh collection", systemImage: "arrow.clockwise").frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(AIcademyOutlineButtonStyle()).disabled(store.isLoading).accessibilityIdentifier("publicLibrary.refresh")
                    Text("Open a pack online to keep a copy on this device. Up to 20 recently opened packs can be kept for offline review. AI chat needs sign-in and internet.")
                        .font(.footnote).foregroundColor(.secondary)
                    Text(APStudyCatalog.practiceNotice).font(.footnote).foregroundColor(.secondary)
                }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
            }.background(AIcademySwiftUIBackground()).navigationTitle("AIcademy packs").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
                .task { await store.refresh() }
                .onAppear { openedIDs = PublicPackOpenedStore.shared.openedIDs }
        }.navigationViewStyle(.stack).foregroundColor(Color(uiColor: AIcademyTheme.ink)).tint(Color(uiColor: AIcademyTheme.cyan))
    }
}

/// "New" until opened, then the best quiz score once one is saved.
struct PublicPackBadges: View {
    let pack: PublicStudyPackSummary
    let openedIDs: Set<String>
    let attempts: [StudyAttempt]

    var body: some View {
        if let score = PublicPackProgress.bestScore(packID: pack.id, attempts: attempts) {
            Label(score.label, systemImage: score.isMastered ? "star.fill" : "checkmark.circle")
                .font(.caption.weight(.bold)).labelStyle(.titleAndIcon)
                .accessibilityIdentifier("publicLibrary.score.\(pack.id)")
        } else if PublicPackProgress.isNew(pack, opened: openedIDs) {
            Text("NEW").font(.caption2.weight(.heavy)).foregroundColor(.white)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Color(uiColor: AIcademyTheme.cyan), in: Capsule())
                .accessibilityLabel("New pack").accessibilityIdentifier("publicLibrary.new.\(pack.id)")
        }
    }
}

@MainActor struct PublicStudyPackView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: PublicStudyLibraryStore
    let summary: PublicStudyPackSummary
    var showsDone = false
    @State private var practice: PracticeDeckRoute?
    @State private var quiz: APPracticeTest?
    @State private var chat: StudyMaterialContext?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if store.isLoading { ProgressView("Opening your study pack…") }
                if let message = store.errorMessage { Text(message).accessibilityIdentifier("publicPack.error") }
                if let pack = store.pack, pack.id == summary.id, pack.version == summary.version {
                    Text(summary.courseTitle).font(.caption.weight(.bold)).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
                    Text(pack.content.title).font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    Text(pack.summary).foregroundColor(.secondary)
                    if store.isAvailableOffline(summary) {
                        Label(store.isUsingCachedPack ? "Using your offline copy" : "Available offline on this device", systemImage: "checkmark.circle.fill")
                            .font(.footnote).accessibilityIdentifier("publicPack.offline")
                    }
                    if !pack.practiceCards.isEmpty {
                        Button {
                            practice = PracticeDeckRoute(title: pack.content.title, subtitle: "AIcademy practice", cards: pack.practiceCards)
                        } label: { Label("Practice \(pack.practiceCards.count) cards", systemImage: "rectangle.stack.fill").frame(maxWidth: .infinity) }
                            .buttonStyle(AIcademyFilledButtonStyle()).accessibilityIdentifier("publicPack.cards")
                    }
                    if !pack.content.questions.isEmpty {
                        Button { quiz = pack.practiceTest } label: {
                            Label("Take \(pack.content.questions.count)-question quiz", systemImage: "checklist").frame(maxWidth: .infinity)
                        }.buttonStyle(AIcademyFilledButtonStyle(fillColor: AIcademyTheme.cyan)).accessibilityIdentifier("publicPack.quiz")
                    }
                    Button { chat = pack.chatContext } label: {
                        Label("Chat with this material", systemImage: "bubble.left.and.bubble.right.fill").frame(maxWidth: .infinity)
                    }.buttonStyle(AIcademyOutlineButtonStyle()).accessibilityIdentifier("publicPack.chat")
                    if !pack.content.notes.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("A little context").font(.system(.title2, design: .rounded).bold())
                            Text(pack.content.notes).textSelection(.enabled).accessibilityIdentifier("publicPack.notes")
                        }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 24))
                    }
                    Text("Original AIcademy practice · Edition \(pack.version). Check explanations against your class resources. Practice results do not predict your AP exam score.")
                        .font(.footnote).foregroundColor(.secondary)
                } else if !store.isLoading {
                    Text("Return to the collection and refresh if this pack has been updated or removed.").font(.subheadline)
                    Button("Try opening again") { Task { await store.open(summary) } }.frame(minHeight: 44)
                }
            }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.background(AIcademySwiftUIBackground()).navigationTitle("Study pack").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if showsDone { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            }
            .task {
                PublicPackOpenedStore.shared.markOpened(summary.id)
                await store.open(summary)
            }
            .onDisappear { store.cancelPending() }
            .sheet(item: $practice) { deck in StudyPracticeSessionView(cards: deck.cards, title: deck.title, subtitle: deck.subtitle) }
            .sheet(item: $quiz) { test in APPracticeTestView(test: test, sourceNotice: "Original AIcademy study pack. Practice guidance, not an official AP exam.") }
            .sheet(item: $chat) { MaterialChatView(context: $0) }
    }
}
