import SwiftUI

private extension APStudyCourse {
    var accent: Color {
        switch id {
        case "ap-biology": return Color(red: 0.86, green: 0.96, blue: 0.89)
        case "ap-calculus-ab": return Color(red: 0.92, green: 0.88, blue: 1)
        default: return Color(red: 1, green: 0.92, blue: 0.82)
        }
    }
}

/// AP is the starting path; the original subject tools remain one tap away.
struct APStudyHomeView: View {
    @AppStorage("preferredAPCourse") private var courseID = "ap-biology"
    @State private var generalStudy = false
    @State private var practice: PracticeDeckRoute?
    @State private var generator: APGeneratorRoute?
    @State private var showingTests = false
    @State private var showingSourceImport = false
    @State private var showingProgress = false
    @State private var showingCoach = false
    @State private var showingTestPrep = false
    @State private var topic = ""
    @FocusState private var topicFocused: Bool
    @StateObject private var packStore = PublicStudyLibraryStore()
    @ObservedObject private var progress = StudyProgressStore.shared
    @State private var openedPackIDs = PublicPackOpenedStore.shared.openedIDs
    @State private var openPack: PublicStudyPackSummary?
    @State private var showingAllPacks = false
    private var course: APStudyCourse { APStudyCatalog.course(id: courseID) ?? APStudyCatalog.biology }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Study mode", selection: $generalStudy) {
                Text("AP study").tag(false)
                Text("All subjects").tag(true)
            }.pickerStyle(.segmented).padding(.horizontal, 22).padding(.vertical, 12)
                .accessibilityIdentifier("studyMode")
            if generalStudy { AIcademyStudyHubView() }
            else { apContent }
        }
        .sheet(item: $practice) { deck in StudyPracticeSessionView(cards: deck.cards, title: deck.title, subtitle: deck.subtitle) }
        .sheet(item: $generator) { route in APGeneratorSheet(route: route) }
        .sheet(isPresented: $showingTests) {
            NavigationView {
                APPracticeTestLibraryView(initialCourseID: course.id)
                    .navigationTitle("AP mini-tests").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { showingTests = false } } }
            }.navigationViewStyle(.stack)
        }
        .sheet(isPresented: $showingSourceImport) {
            SourceStudyView(selection: SourceStudySelection(subject: course.subject, field: course.field, courseID: course.id))
        }
        .sheet(isPresented: $showingProgress) { StudyProgressHubView(initialCourseID: course.id) }
        .sheet(isPresented: $showingCoach) { FreeResponseCoachView(courseID: course.id) }
        .sheet(item: $openPack, onDismiss: { openedPackIDs = PublicPackOpenedStore.shared.openedIDs }) { pack in
            NavigationView { PublicStudyPackView(store: packStore, summary: pack, showsDone: true) }.navigationViewStyle(.stack)
        }
        .sheet(isPresented: $showingAllPacks, onDismiss: { openedPackIDs = PublicPackOpenedStore.shared.openedIDs }) {
            PublicStudyLibraryView(initialCourseID: course.id)
        }
        .task {
            // The Study tab is rebuilt on every visit; avoid refetching the catalog each time.
            guard !packStore.isLoading, HomePackRefresh.isDue() else { return }
            await packStore.refresh()
            if packStore.errorMessage == nil { HomePackRefresh.last = Date() }
        }
        .sheet(isPresented: $showingTestPrep) {
            SourceStudyView(selection: SourceStudySelection(subject: course.subject, field: course.field, courseID: course.id), prepMode: true)
        }
        .tint(Color(uiColor: AIcademyTheme.cyan))
    }

    private var apContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("BIG AP ENERGY").font(.system(.caption, design: .rounded).weight(.bold)).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
                        Text("Small sessions.\nBig “got it.”")
                            .font(.system(.largeTitle, design: .rounded).weight(.heavy)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    AIcademyCarlisleMark(size: 76)
                }
                Text("Build your recall, explain your thinking, and study with your crew.").font(.subheadline).foregroundColor(.secondary)
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Your AP course", selection: $courseID) {
                        ForEach(APStudyCatalog.courses) { Text($0.title).tag($0.id) }
                    }.pickerStyle(.menu).font(.headline).accessibilityIdentifier("ap.coursePicker")
                    Text(course.subtitle).font(.system(.title2, design: .rounded).weight(.bold)).fixedSize(horizontal: false, vertical: true)
                    Label("\(course.starterCards.count) original prompts · works offline", systemImage: "rectangle.stack.fill")
                        .font(.caption.weight(.semibold))
                    Button {
                        practice = PracticeDeckRoute(title: course.title, subtitle: "Original starter practice · available offline", cards: course.practiceCards)
                    } label: { HStack { Text("Start a recall round"); Spacer(); Image(systemName: "play.fill") } }
                        .buttonStyle(AIcademyFilledButtonStyle(fillColor: AIcademyTheme.cyan))
                        .accessibilityIdentifier("ap.startPractice")
                    Button { showingTests = true } label: {
                        HStack { Label("Take a ready-made mini-test", systemImage: "checklist"); Spacer(); Image(systemName: "arrow.right") }
                            .font(.subheadline.weight(.bold)).frame(minHeight: 44)
                    }.accessibilityIdentifier("ap.takeTest")
                }.padding(22).background(course.accent, in: RoundedRectangle(cornerRadius: 26))
                packsSection

                VStack(alignment: .leading, spacing: 14) {
                    Label("WORK THROUGH A TOPIC", systemImage: "sparkles").font(.caption.weight(.bold)).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
                    TextField("e.g. \(course.starterCards[0].topic)", text: $topic)
                        .padding(16).background(Color(uiColor: AIcademyTheme.softSurface), in: RoundedRectangle(cornerRadius: 16))
                        .focused($topicFocused).submitLabel(.done).onSubmit { topicFocused = false }
                        .accessibilityIdentifier("ap.topic")
                    Button {
                        topicFocused = false
                        generator = APGeneratorRoute(course: course, topic: topic.trimmingCharacters(in: .whitespacesAndNewlines))
                    } label: { Label("Create AP practice", systemImage: "pencil.and.outline").frame(maxWidth: .infinity) }
                        .buttonStyle(AIcademyOutlineButtonStyle())
                        .accessibilityIdentifier("ap.generate")
                    Button { topicFocused = false; showingSourceImport = true } label: {
                        Label("Use photos or notes", systemImage: "photo.on.rectangle.angled").frame(maxWidth: .infinity, minHeight: 44)
                    }.font(.subheadline.weight(.bold)).accessibilityIdentifier("ap.importSource")
                    Text("Choose a format next. Carlisle will focus on \(course.shortTitle) reasoning and explanations.")
                        .font(.caption).foregroundColor(.secondary)
                }.padding(22).background(Color.white, in: RoundedRectangle(cornerRadius: 26))
                VStack(alignment: .leading, spacing: 16) {
                    Text("A plan for your next win.").font(.system(.title2, design: .rounded).weight(.bold))
                    Button { showingProgress = true } label: {
                        Label("My progress & daily session", systemImage: "chart.bar.fill").frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(AIcademyFilledButtonStyle()).accessibilityIdentifier("ap.progress")
                    Button { showingCoach = true } label: {
                        Label("Practice with the AP writing coach", systemImage: "pencil.and.outline").frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(AIcademyOutlineButtonStyle()).accessibilityIdentifier("ap.coach")
                    Button { showingTestPrep = true } label: {
                        Label("My test is tomorrow", systemImage: "calendar.badge.clock").frame(maxWidth: .infinity, minHeight: 44)
                    }.font(.headline).accessibilityIdentifier("ap.testTomorrow")
                    Text("Review the tricky ideas, explain your thinking, or turn class notes into a plan.").font(.caption).foregroundColor(.secondary)
                }.padding(22).background(Color.white, in: RoundedRectangle(cornerRadius: 26))
                VStack(alignment: .leading, spacing: 14) {
                    Text("One unit at a time.").font(.system(.title2, design: .rounded).weight(.bold))
                    Text("Start with one original prompt from each unit. Find all three courses in Library.").font(.subheadline).foregroundColor(.secondary)
                    ForEach(course.units) { unit in
                        Button {
                            practice = PracticeDeckRoute(title: course.shortTitle, subtitle: "Unit \(unit.number) · \(unit.title)", cards: course.cards(inUnit: unit.number).map(\.practiceCard))
                        } label: {
                            HStack(spacing: 14) {
                                Text(String(unit.number)).font(.system(.headline, design: .rounded).weight(.bold)).frame(width: 40, height: 40).background(course.accent, in: RoundedRectangle(cornerRadius: 13))
                                Text(unit.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                                Spacer(minLength: 8)
                                Image(systemName: "arrow.up.right")
                            }.padding(14).background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                        }.buttonStyle(.plain).accessibilityIdentifier("ap.unit.\(unit.number)")
                    }
                }
                APSourceNote(course: course)
            }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.foregroundColor(Color(uiColor: AIcademyTheme.ink))
    }
}

@MainActor private enum HomePackRefresh {
    static var last: Date?
    static func isDue(now: Date = Date()) -> Bool { last.map { now.timeIntervalSince($0) > 15 * 60 } ?? true }
}

private extension APStudyHomeView {
    var packsSection: some View {
        let picks = PublicPackProgress.recommended(packStore.summaries, courseID: course.id, opened: openedPackIDs, attempts: progress.attempts)
        let total = packStore.summaries.filter { $0.courseID == course.id }.count
        return VStack(alignment: .leading, spacing: 14) {
            Label("FRESH PRACTICE PACKS", systemImage: "sparkles.rectangle.stack.fill")
                .font(.caption.weight(.bold)).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
            Text("Read a little, then quiz yourself.").font(.system(.title2, design: .rounded).weight(.bold))
            if picks.isEmpty {
                if packStore.isLoading { ProgressView("Checking for new practice…") }
                else {
                    Text("\(course.shortTitle) packs will appear here. Open the collection to check for new ones.")
                        .font(.subheadline).foregroundColor(.secondary)
                }
            }
            ForEach(picks) { pack in
                Button { openPack = pack } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(pack.title).font(.headline).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            Text(pack.contentsLabel).font(.caption.weight(.semibold)).foregroundColor(.secondary)
                            Spacer(minLength: 4)
                            PublicPackBadges(pack: pack, openedIDs: openedPackIDs, attempts: progress.attempts)
                            Image(systemName: "arrow.right")
                        }
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: AIcademyTheme.softSurface), in: RoundedRectangle(cornerRadius: 18))
                }.buttonStyle(.plain).accessibilityIdentifier("home.pack.\(pack.id)")
            }
            Button { showingAllPacks = true } label: {
                HStack {
                    Text(total > picks.count ? "See all \(total) \(course.shortTitle) packs" : "Explore all AIcademy packs")
                    Spacer(); Image(systemName: "arrow.right")
                }.font(.subheadline.weight(.bold)).frame(minHeight: 44)
            }.accessibilityIdentifier("home.allPacks")
        }.padding(22).background(Color.white, in: RoundedRectangle(cornerRadius: 26))
    }
}

struct APLibraryHubView: View {
    @State private var section = 0
    var body: some View {
        VStack(spacing: 0) {
            Picker("Library collection", selection: $section) {
                Text("Tests").tag(0)
                Text("Decks").tag(1)
                Text("Classmates").tag(2)
                Text("My work").tag(3)
            }.pickerStyle(.segmented).padding(.horizontal, 22).padding(.vertical, 12)
                .accessibilityIdentifier("library.collection")
            switch section {
            case 1: APStarterLibraryView()
            case 2: SharedLibrariesView()
            case 3: AIcademyHistoryHubView()
            default: APPracticeTestLibraryView()
            }
        }
    }
}

struct APStarterLibraryView: View {
    @State private var selectedCourse: APStudyCourse?
    @State private var search = ""
    @State private var showingTests = false
    private var results: [APStudyCourse] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return APStudyCatalog.courses.filter { course in
            query.isEmpty || course.title.localizedCaseInsensitiveContains(query)
                || course.units.contains { $0.title.localizedCaseInsensitiveContains(query) }
                || course.starterCards.contains { $0.topic.localizedCaseInsensitiveContains(query) }
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("A little head start.").font(.system(.largeTitle, design: .rounded).weight(.heavy))
                Text("Explore AP starter decks. Every card asks you to explain, connect, or work something out.").font(.subheadline).foregroundColor(.secondary)
                PublicStudyLibraryLink()
                Button { showingTests = true } label: { Label("Browse ready-made AP tests", systemImage: "checklist").frame(maxWidth: .infinity) }
                    .buttonStyle(AIcademyOutlineButtonStyle()).accessibilityIdentifier("library.browseTests")
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                    TextField("Find a course or topic", text: $search).submitLabel(.search).accessibilityIdentifier("library.search")
                    if !search.isEmpty { Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }.accessibilityLabel("Clear search") }
                }.padding(16).background(Color.white, in: RoundedRectangle(cornerRadius: 18))
                if results.isEmpty { Text("No starter deck matches yet. Try Biology, Calculus, or History.").font(.subheadline).padding(.vertical, 20) }
                ForEach(results) { course in
                    Button { selectedCourse = course } label: {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Image(systemName: course.symbol).font(.title2)
                                Spacer()
                                Text("OFFLINE READY").font(.caption2.weight(.bold)).padding(8).background(Color.white.opacity(0.75), in: Capsule())
                            }
                            Text(course.title).font(.system(.title2, design: .rounded).weight(.heavy))
                            Text(course.subtitle).font(.subheadline).multilineTextAlignment(.leading)
                            HStack {
                                Text("\(course.starterCards.count) prompts · \(course.units.count) units").font(.caption.weight(.semibold))
                                Spacer(); Image(systemName: "arrow.right")
                            }
                        }.padding(24).frame(maxWidth: .infinity, alignment: .leading).background(course.accent, in: RoundedRectangle(cornerRadius: 26))
                    }.buttonStyle(.plain).accessibilityIdentifier("library.\(course.id)")
                }
                Text(APStudyCatalog.practiceNotice).font(.footnote).foregroundColor(.secondary)
            }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.foregroundColor(Color(uiColor: AIcademyTheme.ink)).background(AIcademySwiftUIBackground())
            .sheet(item: $selectedCourse) { course in APStarterDeckView(course: course) }
            .sheet(isPresented: $showingTests) {
                NavigationView {
                    APPracticeTestLibraryView()
                        .navigationTitle("AP mini-tests").navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { showingTests = false } } }
                }.navigationViewStyle(.stack)
            }
    }
}

private struct APStarterDeckView: View {
    @Environment(\.dismiss) private var dismiss
    let course: APStudyCourse
    @State private var practice: PracticeDeckRoute?
    @State private var unit = 0
    @State private var chat: StudyMaterialContext?
    private var cards: [APStudyCard] { unit == 0 ? course.starterCards : course.cards(inUnit: unit) }
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Label(course.title, systemImage: course.symbol).font(.system(.title, design: .rounded).weight(.heavy))
                    Text(course.subtitle).font(.subheadline).foregroundColor(.secondary)
                    Picker("Unit", selection: $unit) {
                        Text("All units").tag(0)
                        ForEach(course.units) { Text("\($0.number). \($0.title)").tag($0.number) }
                    }.pickerStyle(.menu).accessibilityIdentifier("library.unitPicker")
                    Button {
                        practice = PracticeDeckRoute(title: course.title, subtitle: "Original AP starter practice · available offline", cards: cards.map(\.practiceCard))
                    } label: { Label("Practice \(cards.count) cards", systemImage: "play.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(AIcademyFilledButtonStyle(fillColor: AIcademyTheme.cyan)).disabled(cards.isEmpty)
                        .accessibilityIdentifier("library.practice")
                    Button {
                        chat = .cards(cards.map(\.practiceCard), title: course.title, sourceLabel: unit == 0 ? "AP starter deck · all units" : "AP starter deck · Unit \(unit)")
                    } label: { Label("Chat with this material", systemImage: "bubble.left.and.bubble.right.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(AIcademyOutlineButtonStyle()).accessibilityIdentifier("library.chat")
                    ForEach(cards) { card in
                        VStack(alignment: .leading, spacing: 10) {
                            Text("UNIT \(card.unitNumber) · \(card.skill)").font(.caption.weight(.bold)).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
                            Text(card.topic).font(.system(.headline, design: .rounded))
                            Text(card.question).font(.subheadline)
                            DisclosureGroup("Reason it through") { Text(card.answer).font(.subheadline).padding(.top, 8) }
                            Button {
                                chat = .cards([card.practiceCard], title: card.topic, sourceLabel: "\(course.shortTitle) · Unit \(card.unitNumber)")
                            } label: { Label("Ask Carlisle about this", systemImage: "sparkles") }.frame(minHeight: 44)
                        }.padding(20).background(Color.white, in: RoundedRectangle(cornerRadius: 24))
                    }
                    APSourceNote(course: course)
                }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
            }.background(AIcademySwiftUIBackground()).navigationTitle("AP starter deck").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }.navigationViewStyle(.stack).tint(Color(uiColor: AIcademyTheme.cyan))
            .sheet(item: $practice) { deck in StudyPracticeSessionView(cards: deck.cards, title: deck.title, subtitle: deck.subtitle) }
            .sheet(item: $chat) { material in MaterialChatView(context: material) }
    }
}

private struct APSourceNote: View {
    let course: APStudyCourse
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(APStudyCatalog.practiceNotice).font(.footnote).foregroundColor(.secondary)
            Link("View the official \(course.shortTitle) course framework", destination: course.frameworkURL).font(.footnote.weight(.semibold))
        }
    }
}

private struct APGeneratorRoute: Identifiable {
    let id = UUID()
    let course: APStudyCourse
    let topic: String
}

private struct APGeneratorSheet: View {
    let route: APGeneratorRoute
    var body: some View {
        AIcademyStandaloneNavigationContainer(title: route.course.shortTitle) {
            let storyboard = UIStoryboard(name: "Main", bundle: nil)
            guard let controller = storyboard.instantiateViewController(withIdentifier: "generatorVC") as? MainViewController else { return UIViewController() }
            controller.subject = route.course.subject
            controller.field = route.course.field
            controller.uiColor = AIcademyTheme.cyan
            controller.initialTopic = route.topic
            controller.apCourse = route.course
            return controller
        }
    }
}
