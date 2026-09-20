import SwiftUI

@MainActor struct StudyProgressHubView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var store: StudyProgressStore
    @State private var courseID: String
    @State private var minutes = 10
    @State private var selectedTest: APPracticeTest?
    @State private var selectedSet: ImportedStudySet?
    @State private var removingSet: ImportedStudySet?

    init(initialCourseID: String = "ap-biology", store: StudyProgressStore? = nil) {
        _courseID = State(initialValue: initialCourseID)
        _store = ObservedObject(wrappedValue: store ?? .shared)
    }

    private var weak: [StudyReviewItem] { store.weakSpots(courseID: courseID) }
    private var courseRounds: [SavedStudyRound] { store.rounds.filter { $0.test.courseID == courseID && !$0.session.isSubmitted } }
    private var completedToday: Int { store.attempts.filter { Calendar.current.isDateInToday($0.completedAt) && $0.test.courseID == courseID }.count }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("A LITTLE BETTER, EVERY TRY").font(.caption.weight(.bold)).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
                            Text("Your next small win.").font(.system(.largeTitle, design: .rounded).weight(.heavy))
                        }
                        Spacer(); AIcademyCarlisleMark(size: 64)
                    }
                    Picker("AP course", selection: $courseID) {
                        ForEach(APStudyCatalog.courses) { Text($0.title).tag($0.id) }
                        Text("Other subjects").tag("")
                    }.pickerStyle(.menu).accessibilityIdentifier("progress.course")
                    dailyCard
                    if !courseRounds.isEmpty {
                        Text("Pick up where you left off").font(.title2.bold())
                        ForEach(courseRounds) { round in
                            Button { selectedTest = round.test } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(round.test.title).font(.headline)
                                        Text("\(round.session.answeredCount) of \(round.session.questions.count) answered · saved offline").font(.caption).foregroundColor(.secondary)
                                    }
                                    Spacer(); Image(systemName: "play.circle.fill").font(.title2)
                                }.padding(18).background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                            }.buttonStyle(.plain).accessibilityIdentifier("progress.resume.\(round.id)")
                        }
                    }
                    weakCard
                    offlineCard
                    if !store.attempts.isEmpty { historyCard }
                    if !store.conflicts.isEmpty {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Choose your saved version").font(.title2.bold())
                            Text("Another device changed the same study item. Your work stays here until you choose; device clock settings never decide the winner.").font(.subheadline)
                            ForEach(store.conflicts) { conflict in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(store.conflictTitle(conflict)).font(.headline)
                                    Text("This device: " + store.conflictSummary(conflict, device: true)).font(.caption)
                                    Text("Cloud: " + store.conflictSummary(conflict, device: false)).font(.caption)
                                    Button("Keep this device's version") { store.resolveConflict(id: conflict.id, useDeviceVersion: true) }
                                        .frame(minHeight: 44).accessibilityIdentifier("progress.conflict.local")
                                    Button("Use the cloud version") { store.resolveConflict(id: conflict.id, useDeviceVersion: false) }
                                        .frame(minHeight: 44).accessibilityIdentifier("progress.conflict.cloud")
                                }.padding(14).background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                            }
                        }.padding(20).background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 24))
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text(store.activeUserID == nil ? "Guest progress stays on this device. Account progress is kept separately when you sign in." : "Answers save on this device as you go. Progress and downloaded study sets sync to your account when connected. Original source photos stay on the device where you chose to keep them.")
                            .font(.footnote).foregroundColor(.secondary)
                        if store.isSyncing { ProgressView("Syncing progress…") }
                        else if store.activeUserID != nil {
                            Button("Sync now") { store.requestSync() }.accessibilityIdentifier("progress.sync")
                        }
                        if let error = store.errorMessage { Text(error).font(.footnote).foregroundColor(.secondary).accessibilityIdentifier("progress.error") }
                    }
                }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
            }.background(AIcademySwiftUIBackground())
                .navigationTitle("My progress").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }.navigationViewStyle(.stack).tint(Color(uiColor: AIcademyTheme.cyan)).foregroundColor(Color(uiColor: AIcademyTheme.ink))
            .sheet(item: $selectedTest) { APPracticeTestView(test: $0, resumeCompletedRound: false, progress: store) }
            .sheet(item: $selectedSet) { set in
                NavigationView {
                    ScrollView { SourceStudyResultContent(studySet: set, isSaved: false).padding(22) }
                        .background(AIcademySwiftUIBackground()).navigationTitle("Offline study set").navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { selectedSet = nil } } }
                }.navigationViewStyle(.stack)
            }
            .alert("Remove downloaded set?", isPresented: Binding(get: { removingSet != nil }, set: { if !$0 { removingSet = nil } })) {
                Button("Cancel", role: .cancel) { removingSet = nil }
                Button("Remove", role: .destructive) { if let removingSet { store.removeOffline(removingSet.id) }; removingSet = nil }
            } message: { Text("This removes the download from your synced study shelf. Your saved My work document and completed attempts remain.") }
            .onAppear { store.requestSync() }
            .onChange(of: scenePhase) { phase in if phase == .active { store.requestSync() } }
            .onChange(of: store.accountRevision) { _ in selectedTest = nil; selectedSet = nil; removingSet = nil }
    }

    private var dailyCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("TODAY'S STUDY MIX", systemImage: "sun.max.fill").font(.caption.bold())
            Text(completedToday == 0 ? "Make ten minutes count." : "\(completedToday) session\(completedToday == 1 ? "" : "s") finished today.")
                .font(.system(.title2, design: .rounded).weight(.bold)).accessibilityIdentifier("progress.today")
            Text("A few earlier mistakes, scheduled reviews, and new ideas. No streak to lose—come back when you can.").font(.subheadline)
            Picker("Available time", selection: $minutes) {
                Text("5 min").tag(5); Text("10 min").tag(10); Text("20 min").tag(20)
            }.pickerStyle(.segmented).accessibilityIdentifier("progress.minutes")
            if let test = store.reviewTest(courseID: courseID, minutes: minutes, daily: true) {
                Button { selectedTest = test } label: { Label("Start my \(minutes)-minute session", systemImage: "play.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(AIcademyFilledButtonStyle()).accessibilityIdentifier("progress.daily")
                Text("\(test.questions.count) questions · time is an estimate, not a countdown").font(.caption)
            } else {
                Text("You're caught up. Your next review appears when it's due, or add a new study set.").font(.subheadline).accessibilityIdentifier("progress.caughtUp")
            }
        }.padding(22).background(Color(red: 0.92, green: 0.88, blue: 1), in: RoundedRectangle(cornerRadius: 26))
    }
    private var weakCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("FIX MY WEAK SPOTS", systemImage: "arrow.counterclockwise").font(.caption.bold())
            Text(weak.isEmpty ? "Every attempt teaches us more." : "\(weak.count) ideas to revisit").font(.system(.title2, design: .rounded).weight(.bold))
                .accessibilityIdentifier("progress.weakCount")
            if weak.isEmpty { Text("Take a mini-test or a quiz from your notes. Missed and unanswered questions will appear here.").font(.subheadline).foregroundColor(.secondary) }
            else {
                ForEach(Array(weak.prefix(3))) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.question.unitNumber > 0 ? "Unit \(item.question.unitNumber)" : item.testTitle).font(.caption.bold()).foregroundColor(.secondary)
                        Text(item.question.prompt).font(.subheadline).lineLimit(3)
                    }
                }
                Button { selectedTest = store.reviewTest(courseID: courseID, minutes: minutes) } label: { Label("Review my weak spots", systemImage: "sparkles").frame(maxWidth: .infinity) }
                    .buttonStyle(AIcademyOutlineButtonStyle()).accessibilityIdentifier("progress.weakReview")
            }
        }.padding(22).background(Color.white, in: RoundedRectangle(cornerRadius: 26))
    }
    private var offlineCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("YOUR OFFLINE SHELF", systemImage: "arrow.down.circle.fill").font(.caption.bold())
            Text("Ready for the bus ride.").font(.system(.title2, design: .rounded).weight(.bold))
            if store.offlineSets.isEmpty { Text("Choose Download for offline on a study set. Its guide, cards, and quiz will be here without a connection. AI chat and generation need internet.").font(.subheadline).foregroundColor(.secondary) }
            ForEach(store.offlineSets) { set in
                HStack {
                    Button { selectedSet = set } label: {
                        VStack(alignment: .leading, spacing: 5) { Text(set.title).font(.headline); Text("\(set.questions.count) questions · offline ready").font(.caption) }
                    }.accessibilityIdentifier("progress.offline.\(set.id)")
                    Spacer()
                    Button { removingSet = set } label: { Image(systemName: "trash").frame(width: 44, height: 44) }.accessibilityLabel("Remove download \(set.title)")
                }
            }
        }.padding(22).background(Color.white, in: RoundedRectangle(cornerRadius: 26))
    }
    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Look how far you've come.").font(.title2.bold())
            ForEach(Array(store.attempts.filter { $0.test.courseID == courseID }.prefix(5))) { attempt in
                HStack {
                    VStack(alignment: .leading) { Text(attempt.test.title).font(.subheadline.bold()); Text(attempt.completedAt, style: .date).font(.caption).foregroundColor(.secondary) }
                    Spacer(); Text("\(attempt.score)/\(attempt.questions.count)").font(.headline)
                }.padding(14).background(Color.white, in: RoundedRectangle(cornerRadius: 16))
            }
            if store.attempts.count >= 3 { Label("Three tries braver · Carlisle's practice sticker", systemImage: "star.circle.fill").font(.subheadline.bold()).foregroundColor(Color(uiColor: AIcademyTheme.cyan)) }
        }
    }
}
