import SwiftUI

struct APPracticeTestLibraryView: View {
    @State private var courseID: String
    @State private var selectedTest: APPracticeTest?

    init(initialCourseID: String = "all") {
        _courseID = State(initialValue: initialCourseID)
    }

    private var tests: [APPracticeTest] {
        courseID == "all" ? APPracticeTestCatalog.tests : APPracticeTestCatalog.tests(forCourseID: courseID)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Label("READY WHEN YOU ARE", systemImage: "checklist")
                    .font(.system(.caption, design: .rounded).weight(.bold)).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
                Text("Put it to the test.").font(.system(.largeTitle, design: .rounded).weight(.heavy))
                Text("Short AP practice tests. Choose your answers, check your reasoning, and give the tricky ones another go.")
                    .font(.subheadline).foregroundColor(.secondary)
                Picker("AP course", selection: $courseID) {
                    Text("All AP courses").tag("all")
                    ForEach(APStudyCatalog.courses) { Text($0.title).tag($0.id) }
                }.pickerStyle(.menu).accessibilityIdentifier("tests.coursePicker")
                ForEach(tests) { test in
                    Button { selectedTest = test } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text(APStudyCatalog.course(id: test.courseID)?.shortTitle ?? "AP practice").font(.caption.weight(.bold))
                                Spacer()
                                Label("Offline", systemImage: "checkmark.circle.fill").font(.caption)
                            }.foregroundColor(Color(uiColor: AIcademyTheme.cyan))
                            Text(test.title).font(.system(.title2, design: .rounded).weight(.bold))
                            Text(test.summary).font(.subheadline).foregroundColor(.secondary)
                            HStack {
                                Text("\(test.questions.count) questions · Untimed").font(.caption.weight(.semibold))
                                Spacer()
                                Label("Take test", systemImage: "arrow.right").font(.subheadline.weight(.bold))
                            }
                        }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 24))
                    }.buttonStyle(.plain).accessibilityIdentifier("tests.\(test.id)")
                }
                Text("Original mini-tests by AIcademy. Practice scores count correct answers here; they do not predict an AP exam score.")
                    .font(.footnote).foregroundColor(.secondary)
            }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.background(AIcademySwiftUIBackground())
            .foregroundColor(Color(uiColor: AIcademyTheme.ink)).tint(Color(uiColor: AIcademyTheme.cyan))
            .sheet(item: $selectedTest) { test in APPracticeTestView(test: test) }
    }
}

struct APPracticeTestView: View {
    @Environment(\.dismiss) private var dismiss
    let test: APPracticeTest
    private let sourceNotice: String?
    @State private var session: APTestSession
    @State private var confirmSubmit = false
    @State private var confirmExit = false
    @State private var chat: StudyMaterialContext?

    init(test: APPracticeTest, sourceNotice: String? = nil) {
        self.test = test
        self.sourceNotice = sourceNotice
        _session = State(initialValue: APTestSession(test: test))
    }

    var body: some View {
        NavigationView {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        Color.clear.frame(height: 1).id("test-top")
                        if session.isSubmitted { results }
                        else if let question = session.currentQuestion { questionContent(question) }
                        else { Text("This test has no questions yet.").font(.headline) }
                    }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
                }
                .onChange(of: session.currentIndex) { _ in reader.scrollTo("test-top", anchor: .top) }
                .onChange(of: session.isSubmitted) { _ in reader.scrollTo("test-top", anchor: .top) }
                .background(AIcademySwiftUIBackground())
            }
            .navigationTitle(session.isSubmitted ? "Your results" : (APStudyCatalog.course(id: test.courseID)?.shortTitle ?? "Practice test"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        if !session.isSubmitted && session.answeredCount > 0 { confirmExit = true } else { dismiss() }
                    }.accessibilityIdentifier("test.close")
                }
            }
        }
        .navigationViewStyle(.stack).tint(Color(uiColor: AIcademyTheme.cyan)).foregroundColor(Color(uiColor: AIcademyTheme.ink))
        .interactiveDismissDisabled(!session.isSubmitted && session.answeredCount > 0)
        .alert("Submit this round?", isPresented: $confirmSubmit) {
            Button("Keep working", role: .cancel) {}
            Button("Submit answers") { _ = session.submit() }.accessibilityIdentifier("test.confirmSubmit")
        } message: {
            Text(session.unansweredCount == 0 ? "You’ll see your score and explanations. Answers are locked after submitting." : "\(session.unansweredCount) unanswered questions will count as missed. You can review them afterward.")
        }
        .alert("Leave this test?", isPresented: $confirmExit) {
            Button("Keep working", role: .cancel) {}
            Button("Leave test", role: .destructive) { dismiss() }
        } message: { Text("This unfinished round is not saved. Stay here to keep your answers.") }
        .sheet(item: $chat) { material in MaterialChatView(context: material) }
    }

    private func questionContent(_ question: APTestQuestion) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Label("QUESTION \(session.currentIndex + 1) OF \(session.questions.count)", systemImage: "pencil.circle.fill")
                    .font(.caption.weight(.bold)).accessibilityIdentifier("test.progress")
                Spacer()
                Text("\(session.answeredCount) answered").font(.caption).foregroundColor(.secondary)
            }.foregroundColor(Color(uiColor: AIcademyTheme.cyan))
            ProgressView(value: Double(session.answeredCount), total: Double(max(session.questions.count, 1)))
                .accessibilityLabel("Questions answered").accessibilityValue("\(session.answeredCount) of \(session.questions.count)")
            Text(test.title).font(.system(.headline, design: .rounded)).foregroundColor(.secondary)
            Text(question.prompt).font(.system(.title3, design: .rounded).weight(.bold))
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("test.question")
            VStack(spacing: 12) {
                ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                    let selected = session.selectedAnswers[question.id] == index
                    Button { session.select(optionIndex: index, forQuestionID: question.id) } label: {
                        HStack(alignment: .top, spacing: 14) {
                            Text(String(UnicodeScalar(65 + index)!))
                                .font(.system(.headline, design: .rounded)).frame(width: 30, height: 30)
                                .background(Color(uiColor: AIcademyTheme.cyan).opacity(0.12), in: Circle())
                            Text(option).font(.body).frame(maxWidth: .infinity, alignment: .leading)
                            if selected { Image(systemName: "checkmark.circle.fill").foregroundColor(Color(uiColor: AIcademyTheme.cyan)) }
                        }.padding(16).background(selected ? Color(uiColor: AIcademyTheme.cyan).opacity(0.1) : Color.white, in: RoundedRectangle(cornerRadius: 20))
                            .overlay(RoundedRectangle(cornerRadius: 20).stroke(selected ? Color(uiColor: AIcademyTheme.cyan) : Color(uiColor: AIcademyTheme.border), lineWidth: selected ? 2 : 1))
                    }.buttonStyle(.plain).accessibilityIdentifier("test.option.\(index)")
                        .accessibilityAddTraits(selected ? [.isSelected] : [])
                }
            }
            HStack(spacing: 14) {
                Button("Back") { session.go(to: session.currentIndex - 1) }
                    .buttonStyle(AIcademyOutlineButtonStyle()).disabled(session.currentIndex == 0)
                Spacer(minLength: 0)
                if session.currentIndex < session.questions.count - 1 {
                    Button("Next") { session.go(to: session.currentIndex + 1) }
                        .buttonStyle(AIcademyFilledButtonStyle()).accessibilityIdentifier("test.next")
                } else {
                    Button("Submit test") { confirmSubmit = true }
                        .buttonStyle(AIcademyFilledButtonStyle()).accessibilityIdentifier("test.submit")
                }
            }
            Text("You can change answers before submitting. Explanations and AI review unlock after your round.")
                .font(.footnote).foregroundColor(.secondary)
        }
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: 20) {
            Label("EVERY TRY TEACHES YOU SOMETHING", systemImage: "sparkles")
                .font(.caption.weight(.bold)).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
            Text("Nice work showing up.").font(.system(.largeTitle, design: .rounded).weight(.heavy))
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(session.score ?? 0) / \(session.questions.count)").font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .accessibilityIdentifier("test.score")
                Text("correct this round").font(.subheadline)
            }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(red: 0.86, green: 0.96, blue: 0.89), in: RoundedRectangle(cornerRadius: 24))
            Button {
                chat = .testReview(test: test, questions: session.questions, selectedAnswers: session.selectedAnswers)
            } label: { Label("Talk through my results", systemImage: "bubble.left.and.bubble.right.fill").frame(maxWidth: .infinity) }
                .buttonStyle(AIcademyFilledButtonStyle()).accessibilityIdentifier("test.chatResults")
            if !session.missedQuestions.isEmpty {
                Button { _ = session.retakeMissed() } label: { Label("Retry \(session.missedQuestions.count) missed questions", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity) }
                    .buttonStyle(AIcademyOutlineButtonStyle()).accessibilityIdentifier("test.retryMissed")
            }
            Text("Check the why.").font(.system(.title2, design: .rounded).weight(.bold))
            ForEach(Array(session.questions.enumerated()), id: \.element.id) { index, question in
                let questionNumber = (test.questions.firstIndex(where: { $0.id == question.id }) ?? index) + 1
                let selected = session.selectedAnswers[question.id]
                let correct = selected == question.correctOptionIndex
                VStack(alignment: .leading, spacing: 12) {
                    Label("Question \(questionNumber) · \(correct ? "Correct" : selected == nil ? "Unanswered" : "Review")", systemImage: correct ? "checkmark.circle.fill" : "arrow.counterclockwise.circle.fill")
                        .font(.caption.weight(.bold)).foregroundColor(correct ? Color(red: 0.08, green: 0.42, blue: 0.40) : Color(uiColor: AIcademyTheme.cyan))
                    Text(question.prompt).font(.headline)
                    Text("Your answer: \(selected.flatMap { question.options.indices.contains($0) ? "\(String(UnicodeScalar(65 + $0)!)). \(question.options[$0])" : nil } ?? "Not answered")").font(.subheadline).foregroundColor(.secondary)
                    Text("Correct answer: \(String(UnicodeScalar(65 + question.correctOptionIndex)!)). \(question.options[question.correctOptionIndex])").font(.subheadline.weight(.semibold))
                    Text(question.explanation).font(.body).fixedSize(horizontal: false, vertical: true)
                    Button {
                        chat = .testReview(test: test, questions: [question], selectedAnswers: session.selectedAnswers)
                    } label: { Label("Ask Carlisle about this", systemImage: "sparkles") }
                        .frame(minHeight: 44)
                }.padding(20).background(Color.white, in: RoundedRectangle(cornerRadius: 24))
            }
            Button("Retake full test") { session.reset() }.frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("test.restart")
            Text(sourceNotice ?? "This is an original practice mini-test, not an official AP exam or predicted exam score. Your results stay in this session.")
                .font(.footnote).foregroundColor(.secondary)
        }
    }
}
