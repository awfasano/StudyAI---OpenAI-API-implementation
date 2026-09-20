import SwiftUI

@MainActor struct FreeResponseCoachView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var store: FreeResponseCoachStore
    @State private var isRevising = false
    @State private var showingHint = false
    @State private var showingModel = false
    @State private var showingSignIn = false
    @State private var confirmClose = false
    @State private var pendingPromptID: String?
    @State private var confirmPromptChange = false
    @FocusState private var answerFocused: Bool
    private let onClose: (() -> Void)?

    init(courseID: String? = nil, onClose: (() -> Void)? = nil) {
        let coach = FreeResponseCoachStore(courseID: courseID)
        _store = StateObject(wrappedValue: coach)
        _isRevising = State(initialValue: !coach.draft.isEmpty)
        self.onClose = onClose
    }
    #if DEBUG
    init(previewCourseID: String? = nil) {
        _store = StateObject(wrappedValue: FreeResponseCoachStore.preview(courseID: previewCourseID))
        self.onClose = nil
    }
    #endif

    private var busy: Bool { store.isSending || store.isRecordingUsage }
    private var hasDraft: Bool { !store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationView {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        Color.clear.frame(height: 1).id("coach-top")
                        introduction
                        promptCard
                        if let error = store.errorMessage {
                            Label(error, systemImage: "exclamationmark.circle")
                                .font(.subheadline).padding(16).frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.orange.opacity(0.13), in: RoundedRectangle(cornerRadius: 18))
                                .accessibilityIdentifier("coach.error")
                            if store.canStartNewRequest {
                                Button("Start new request · uses another session") { Task { await store.startNewRequest() } }.frame(minHeight: 44).disabled(store.isSending)
                            }
                        }
                        if let message = store.historyMessage {
                            Text(message).font(.footnote).foregroundColor(.secondary).accessibilityIdentifier("coach.historyNotice")
                        }
                        if store.latestAttempt == nil || isRevising { composer }
                        if let attempt = store.latestAttempt {
                            feedbackCard(attempt).id("coach-feedback")
                            if !isRevising {
                                Button {
                                    store.reviseLatest(); isRevising = true
                                    answerFocused = true
                                    DispatchQueue.main.async { reader.scrollTo("coach-composer", anchor: .center) }
                                } label: { Label("Improve my response", systemImage: "pencil.and.outline").frame(maxWidth: .infinity) }
                                    .buttonStyle(AIcademyFilledButtonStyle()).disabled(busy).accessibilityIdentifier("coach.revise")
                            }
                            attemptHistory
                        }
                        resources
                    }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
                }.background(AIcademySwiftUIBackground())
                    .onChange(of: store.latestAttempt?.id) { _ in
                        isRevising = !store.draft.isEmpty; showingHint = false; showingModel = false
                        if store.latestAttempt != nil { reader.scrollTo("coach-feedback", anchor: .top) }
                    }
                    .onChange(of: store.prompt.id) { _ in
                        isRevising = !store.draft.isEmpty; showingHint = false; showingModel = false
                        reader.scrollTo("coach-top", anchor: .top)
                    }
                    .onChange(of: store.accountRevision) { _ in
                        isRevising = !store.draft.isEmpty; showingHint = false; showingModel = false
                        answerFocused = false
                    }
            }
            .navigationTitle("Free-response coach").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { if (hasDraft && !store.isDraftSaved) || store.isSending { confirmClose = true } else { close() } }
                        .accessibilityIdentifier("coach.close")
                }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done typing") { answerFocused = false } }
            }
        }.navigationViewStyle(.stack)
            .tint(Color(uiColor: AIcademyTheme.cyan)).foregroundColor(Color(uiColor: AIcademyTheme.ink))
            .interactiveDismissDisabled((hasDraft && !store.isDraftSaved) || store.isSending)
            .alert("Leave your draft?", isPresented: $confirmClose) {
                Button("Keep writing", role: .cancel) {}
                Button("Leave", role: .destructive) { close() }
            } message: { Text(store.isDraftSaved ? "Your draft is saved on this device. A feedback request may still finish on the server after you leave." : "Your latest draft hasn't been saved and will be cleared from this screen. Completed attempts stay on this device unless a save error was shown. A feedback request may still finish on the server after you leave.") }
            .alert("Switch practice prompts?", isPresented: $confirmPromptChange) {
                Button("Keep writing", role: .cancel) { pendingPromptID = nil }
                Button("Switch prompt", role: .destructive) {
                    if let pendingPromptID { store.selectPrompt(id: pendingPromptID) }
                    pendingPromptID = nil
                }
            } message: { Text("The latest draft edits haven't been saved and will be cleared from this screen. Previously saved drafts and completed attempts remain on this device.") }
            .sheet(isPresented: $showingSignIn) {
                NavigationView {
                    AIcademyLoginView().environmentObject(AIcademyAppSession.shared)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showingSignIn = false } } }
                }.navigationViewStyle(.stack)
            }
            .onDisappear { store.cancelPending() }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 14) {
            if store.isPreview {
                Label("Local preview · fixed feedback · no AI or saved history", systemImage: "hammer")
                    .font(.caption.weight(.semibold)).foregroundColor(.secondary).accessibilityIdentifier("coach.preview")
                Text("The first feedback request shows an example connection error. Retry to explore the feedback and revision tools.")
                    .font(.footnote).foregroundColor(.secondary)
            }
            HStack(spacing: 12) {
                AIcademyCarlisleMark(size: 48)
                Text("Explain it. Then sharpen it.").font(.system(.title2, design: .rounded).weight(.heavy))
            }
            Text("Write your reasoning, find the missing connection, and try again.").font(.subheadline).foregroundColor(.secondary)
            Menu {
                ForEach(FreeResponseCatalog.prompts) { prompt in
                    Button(prompt.courseTitle) {
                        guard prompt.id != store.prompt.id else { return }
                        if hasDraft && !store.isDraftSaved { pendingPromptID = prompt.id; confirmPromptChange = true }
                        else { store.selectPrompt(id: prompt.id) }
                    }
                }
            } label: {
                HStack { Label(store.prompt.courseTitle, systemImage: "graduationcap.fill"); Spacer(); Image(systemName: "chevron.down") }
                    .font(.headline).padding(16).background(Color.white, in: RoundedRectangle(cornerRadius: 18))
            }.disabled(busy).accessibilityIdentifier("coach.course")
        }
    }

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("ORIGINAL PRACTICE · \(store.prompt.unitLabel.uppercased())", systemImage: "pencil.tip.crop.circle")
                .font(.caption.weight(.bold)).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
            Text(store.prompt.title).font(.system(.title2, design: .rounded).weight(.bold))
            Text(store.prompt.task).font(.body).textSelection(.enabled).accessibilityIdentifier("coach.prompt")
            Divider()
            Text("What to practice").font(.headline)
            ForEach(store.prompt.criteria) { criterion in
                Label(criterion.title, systemImage: "checkmark.circle").font(.subheadline)
            }
        }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 24))
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isRevising ? "Your next draft" : "Your reasoning").font(.system(.title2, design: .rounded).weight(.bold))
            Text("Type or paste your explanation or worked solution. Include the steps you want feedback on.").font(.subheadline).foregroundColor(.secondary)
            TextEditor(text: $store.draft).frame(minHeight: 210).padding(10)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(uiColor: AIcademyTheme.border)))
                .focused($answerFocused).disabled(busy).accessibilityLabel("Your free-response answer").accessibilityIdentifier("coach.answer")
            Text("\(store.draft.count) / 6,000 characters").font(.caption)
                .foregroundColor(store.draft.count > FreeResponseLimits.answerCharacters || store.draft.utf8.count > FreeResponseLimits.answerBytes ? .red : .secondary)
            if let message = store.draftSaveMessage {
                Text(message).font(.footnote).foregroundColor(.secondary).accessibilityIdentifier("coach.draftSaveError")
                Button("Retry saving draft") { store.saveCurrentDraft() }.frame(minHeight: 44)
            } else if store.isDraftSaved && hasDraft {
                Label("Draft saved on this device", systemImage: "checkmark.circle").font(.caption).foregroundColor(.secondary)
                    .accessibilityIdentifier("coach.draftSaved")
            }
            if !store.isSignedIn {
                Text("You can read prompts and draft offline. Sign in to request AI feedback; signing in starts a fresh private draft.")
                    .font(.footnote).foregroundColor(.secondary)
                Button("Sign in for feedback") { showingSignIn = true }
                    .buttonStyle(AIcademyOutlineButtonStyle()).accessibilityIdentifier("coach.signIn")
            }
            Button {
                answerFocused = false
                Task { await store.submit() }
            } label: {
                HStack {
                    if busy { ProgressView() }
                    Label(store.isSending ? "Reading your reasoning…" : store.isRecordingUsage ? "Syncing study use…" : store.errorMessage != nil ? "Retry feedback" : "Get practice feedback", systemImage: "sparkles")
                }.frame(maxWidth: .infinity)
            }.buttonStyle(AIcademyFilledButtonStyle()).disabled(!store.canSubmit).accessibilityIdentifier("coach.submit")
            Text("With your permission, submitting sends this response to OpenAI and uses one study generation. Feedback, including quoted parts of your answer, is privately cached on our server for retries and queued for deletion after one hour. The last 30 completed attempts stay on this device for your account.")
                .font(.footnote).foregroundColor(.secondary)
        }.id("coach-composer")
    }

    private func feedbackCard(_ attempt: FreeResponseAttempt) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("YOUR NEXT STEP", systemImage: "sparkles").font(.caption.weight(.bold)).foregroundColor(Color(uiColor: AIcademyTheme.cyan))
            Text("Feedback on attempt \(store.promptAttempts.count)").font(.system(.title2, design: .rounded).weight(.bold))
                .accessibilityIdentifier("coach.feedback")
            Text(attempt.feedback.summary).font(.body)
            DisclosureGroup("Read your submitted answer") { Text(attempt.answer).font(.body).textSelection(.enabled).padding(.top, 8) }
            ForEach(attempt.feedback.criteria) { feedback in
                VStack(alignment: .leading, spacing: 10) {
                    Text(store.prompt.criteria.first { $0.id == feedback.criterionID }?.title ?? "Practice criterion").font(.headline)
                    Label(feedback.status.label, systemImage: statusSymbol(feedback.status)).font(.subheadline.weight(.semibold))
                        .foregroundColor(feedback.status == .shown ? Color(red: 0.08, green: 0.42, blue: 0.40) : Color(uiColor: AIcademyTheme.cyan))
                    if let prior = store.promptAttempts.dropLast().last?.feedback.criteria.first(where: { $0.id == feedback.criterionID }) {
                        Text("Previous attempt: \(prior.status.label)").font(.caption).foregroundColor(.secondary)
                    }
                    if !feedback.evidenceQuote.isEmpty {
                        Text("From your answer: “\(feedback.evidenceQuote)”").font(.subheadline).italic().textSelection(.enabled)
                    }
                    Text(feedback.explanation).font(.subheadline)
                    Text("Try next: \(feedback.nextStep)").font(.subheadline.weight(.medium))
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 18))
            }
            if showingHint {
                Label(attempt.feedback.hint, systemImage: "lightbulb.fill").font(.body).accessibilityIdentifier("coach.hint")
                if showingModel {
                    Text("One possible response").font(.headline)
                    Text(store.prompt.modelAnswer).font(.body).textSelection(.enabled).accessibilityIdentifier("coach.modelAnswer")
                    Text("Other well-supported responses can also work. Try your next draft in your own words.").font(.footnote).foregroundColor(.secondary)
                } else {
                    Button("Compare with a model response") { showingModel = true }.frame(minHeight: 44).accessibilityIdentifier("coach.showModel")
                }
            } else {
                Button { showingHint = true } label: { Label("Give me a hint first", systemImage: "lightbulb").frame(maxWidth: .infinity) }
                    .buttonStyle(AIcademyOutlineButtonStyle()).accessibilityIdentifier("coach.showHint")
            }
        }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 0.89, green: 0.95, blue: 0.92), in: RoundedRectangle(cornerRadius: 24))
    }

    private var attemptHistory: some View {
        DisclosureGroup("Your attempts · \(store.promptAttempts.count)") {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(Array(store.promptAttempts.enumerated()).reversed(), id: \.element.id) { index, attempt in
                    DisclosureGroup("Attempt \(index + 1) · \(attempt.createdAt.formatted(date: .abbreviated, time: .shortened))") {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(attempt.answer).font(.body).textSelection(.enabled)
                            Text(attempt.feedback.summary).font(.subheadline.weight(.medium))
                            ForEach(attempt.feedback.criteria) { item in
                                Text("\(store.prompt.criteria.first { $0.id == item.criterionID }?.title ?? "Criterion"): \(item.status.label)\n\(item.explanation)")
                                    .font(.subheadline)
                            }
                        }.padding(.top, 10)
                    }
                }
            }.padding(.top, 12)
        }.padding(20).background(Color.white, in: RoundedRectangle(cornerRadius: 22)).accessibilityIdentifier("coach.history")
    }

    private var resources: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(FreeResponseCatalog.notice).font(.footnote).foregroundColor(.secondary)
            Link(destination: store.prompt.resourceURL) {
                Label("College Board scoring examples for this course", systemImage: "arrow.up.right.square").font(.footnote.weight(.semibold))
            }
            Text("Our practice checks focus on course skills. The linked official examples use their own question-specific criteria. This coach is not affiliated with College Board.")
                .font(.caption).foregroundColor(.secondary)
        }
    }

    private func statusSymbol(_ status: FreeResponseCriterionFeedback.Status) -> String {
        switch status {
        case .shown: return "checkmark.circle.fill"
        case .developing: return "arrow.up.right.circle"
        case .notYet: return "pencil.circle"
        case .uncertain: return "questionmark.circle"
        }
    }
    private func close() { store.cancelPending(); if let onClose { onClose() } else { dismiss() } }
}
