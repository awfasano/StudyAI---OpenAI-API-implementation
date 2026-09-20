import SwiftUI

@MainActor struct MaterialChatView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var store: MaterialChatStore
    @State private var showingSource = false
    @State private var showingSignIn = false
    @State private var confirmClear = false
    @FocusState private var composerFocused: Bool
    private let onClose: (() -> Void)?

    init(context: StudyMaterialContext, onClose: (() -> Void)? = nil) {
        _store = StateObject(wrappedValue: MaterialChatStore(context: context))
        self.onClose = onClose
    }

    #if DEBUG
    init(previewStore: MaterialChatStore) {
        _store = StateObject(wrappedValue: previewStore)
        self.onClose = nil
    }
    #endif

    private var canSend: Bool {
        store.isSignedIn && !store.requiresReopen && !store.isSending
        && !store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && store.draft.count <= MaterialChatLimits.questionCharacters
        && store.draft.utf8.count <= MaterialChatLimits.questionBytes
    }

    var body: some View {
        NavigationView {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        referenceCard
                        if store.isSignedIn && !store.requiresReopen && store.messages.isEmpty && !store.isSending {
                            VStack(alignment: .leading, spacing: 14) {
                                HStack(spacing: 12) {
                                    AIcademyCarlisleMark(size: 42)
                                    Text("Let’s work through it.").font(.system(.title2, design: .rounded).weight(.bold))
                                }
                                Text("Carlisle will use the attached material and your recent conversation to help explain the ideas.")
                                    .font(.subheadline).foregroundColor(.secondary)
                                ForEach(["Explain the main idea in simpler terms.", "Walk me through the reasoning step by step.", "Give me a similar question to try."], id: \.self) { prompt in
                                    Button { store.draft = prompt; composerFocused = true } label: {
                                        Label(prompt, systemImage: "sparkles")
                                            .font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                                            .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                                            .background(Color.white, in: RoundedRectangle(cornerRadius: 18))
                                    }.buttonStyle(.plain).disabled(!store.isSignedIn || store.requiresReopen)
                                }
                            }.accessibilityIdentifier("chat.introduction")
                        }
                        ForEach(store.messages) { message in
                            messageBubble(message.content, isUser: message.role == .user)
                        }
                        if let question = store.pendingQuestion {
                            messageBubble(question, isUser: true)
                            HStack(spacing: 12) { ProgressView(); Text("Carlisle is thinking…").font(.subheadline) }
                                .padding(16).accessibilityIdentifier("chat.loading")
                        }
                        if let error = store.errorMessage {
                            VStack(alignment: .leading, spacing: 10) {
                                Label(error, systemImage: "exclamationmark.circle").font(.subheadline).accessibilityIdentifier("chat.error")
                                if store.canRetry { Button("Retry question") { Task { await store.retry() } }.frame(minHeight: 44).accessibilityIdentifier("chat.retry") }
                                if store.canStartNewRequest {
                                    Button("Start new request · uses another session") { Task { await store.startNewRequest() } }.frame(minHeight: 44)
                                }
                            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                        }
                        if !store.isSignedIn && !store.requiresReopen {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Sign in for AI chat").font(.headline)
                                Text("Reading and practice work without an account. Sign in to ask Carlisle questions, then reopen this material.").font(.subheadline).foregroundColor(.secondary)
                                Button("Sign in") { showingSignIn = true }
                                    .buttonStyle(AIcademyFilledButtonStyle()).accessibilityIdentifier("chat.signIn")
                            }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 22))
                        }
                        Color.clear.frame(height: 1).id("chat-bottom")
                    }.padding(20).frame(maxWidth: 650).frame(maxWidth: .infinity)
                }.background(AIcademySwiftUIBackground())
                    .onChange(of: store.messages.count) { _ in reader.scrollTo("chat-bottom", anchor: .bottom) }
                    .onChange(of: store.isSending) { _ in reader.scrollTo("chat-bottom", anchor: .bottom) }
                    .onChange(of: composerFocused) { focused in if focused { reader.scrollTo("chat-bottom", anchor: .bottom) } }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { composer }
            .navigationTitle("Ask Carlisle").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { store.cancelPending(); if let onClose { onClose() } else { dismiss() } }.accessibilityIdentifier("chat.close")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { confirmClear = true } label: { Image(systemName: "arrow.counterclockwise") }
                        .accessibilityLabel("Start a new chat").disabled(store.messages.isEmpty && store.draft.isEmpty)
                }
            }
        }
        .navigationViewStyle(.stack).tint(Color(uiColor: AIcademyTheme.cyan)).foregroundColor(Color(uiColor: AIcademyTheme.ink))
        .alert("Start a new chat?", isPresented: $confirmClear) {
            Button("Cancel", role: .cancel) {}
            Button("Clear conversation", role: .destructive) { store.clearConversation() }
        } message: { Text("This removes the conversation and draft from this session. The study material stays attached.") }
        .sheet(isPresented: $showingSource) { sourceSheet }
        .sheet(isPresented: $showingSignIn) {
            NavigationView {
                AIcademyLoginView().environmentObject(AIcademyAppSession.shared)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showingSignIn = false } } }
            }.navigationViewStyle(.stack)
        }
        .onDisappear { store.cancelPending() }
    }

    private var referenceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("MATERIAL IN THIS CHAT", systemImage: "doc.text.fill").font(.caption.weight(.bold))
                .foregroundColor(Color(uiColor: AIcademyTheme.cyan))
            Text(store.context.title).font(.system(.title3, design: .rounded).weight(.bold)).accessibilityIdentifier("chat.materialTitle")
            if !store.context.sourceLabel.isEmpty { Text(store.context.sourceLabel).font(.caption).foregroundColor(.secondary) }
            if store.context.isTruncated {
                Text("This chat uses the beginning of this long material. Open an individual card or question to focus on a later section.").font(.caption).foregroundColor(.secondary)
            }
            Button { composerFocused = false; showingSource = true } label: {
                Text("View attached material").font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .disabled(store.context.body.isEmpty).accessibilityIdentifier("chat.viewMaterial")
            Text("With your permission, your question, attached material, and recent chat are sent to OpenAI. Replies are privately cached on our server for retries and queued for deletion after one hour.")
                .font(.caption).foregroundColor(.secondary)
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: AIcademyTheme.cyan).opacity(0.1), in: RoundedRectangle(cornerRadius: 22))
    }

    private func messageBubble(_ content: String, isUser: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(isUser ? "You" : "Carlisle").font(.caption.weight(.bold))
            Text(content).font(.body).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .foregroundColor(isUser ? .white : Color(uiColor: AIcademyTheme.ink))
            .background(isUser ? Color(uiColor: AIcademyTheme.cyan) : .white, in: RoundedRectangle(cornerRadius: 22))
            .accessibilityIdentifier(isUser ? "chat.userMessage" : "chat.assistantMessage")
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ask about the material").font(.caption.weight(.bold))
            TextEditor(text: $store.draft)
                .frame(height: 70).padding(6)
                .background(Color(uiColor: AIcademyTheme.softSurface), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(uiColor: AIcademyTheme.border)))
                .focused($composerFocused).disabled(!store.isSignedIn || store.requiresReopen || store.isSending)
                .accessibilityLabel("Your question about the material").accessibilityIdentifier("chat.composer")
            HStack {
                Text("\(store.draft.count) / 1,500").font(.caption).foregroundColor(store.draft.count > 1500 ? .red : .secondary)
                Spacer()
                if composerFocused { Button("Hide keyboard") { composerFocused = false }.font(.caption).frame(minHeight: 44) }
                Button {
                    composerFocused = false
                    Task { await store.send() }
                } label: { Label("Send", systemImage: "arrow.up.circle.fill").font(.headline) }
                    .disabled(!canSend).opacity(canSend ? 1 : 0.4).frame(minHeight: 44).accessibilityIdentifier("chat.send")
            }
            Text("AI can make mistakes. Check important details against your course materials.")
                .font(.caption2).foregroundColor(.secondary)
        }.padding(.horizontal, 20).padding(.vertical, 10).frame(maxWidth: 650).frame(maxWidth: .infinity)
            .background(Color.white).overlay(alignment: .top) { Divider() }
    }

    private var sourceSheet: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(store.context.title).font(.system(.title2, design: .rounded).weight(.bold))
                    Text(MaterialSourcePreview.readable(store.context.body)).font(.body).textSelection(.enabled)
                        .accessibilityIdentifier("chat.sourceBody")
                }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity, alignment: .leading)
            }.navigationTitle("Attached material").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { showingSource = false } } }
        }.navigationViewStyle(.stack)
    }
}

/// Only the on-screen preview strips document markup. The model receives the
/// original bounded reference, so script-backed legacy flashcard data isn't lost.
private enum MaterialSourcePreview {
    static func readable(_ body: String) -> String {
        guard body.range(of: "<(html|div|p|script|!DOCTYPE)\\b", options: [.regularExpression, .caseInsensitive]) != nil else { return body }
        let visible = body
            .replacingOccurrences(of: "(?is)<(script|style)[^>]*>.*?</\\1>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "(?i)<br\\s*/?>|</(?:p|div|li|h[1-6])>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#39;", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return visible.isEmpty ? "This is an interactive document. Return to the material to view its cards; the document is attached to this chat." : visible
    }
}

#if DEBUG
/// Isolated UI verification: no Firebase identity, network client, or live reply.
struct MaterialChatPreviewView: View {
    @StateObject private var store = MaterialChatStore(
        context: StudyMaterialContext(id: "local-preview", title: "Water potential", body: "Card 1: A membrane passes water but not sucrose. At equal initial pressure, water moves toward the more concentrated sucrose solution because it has lower water potential.", sourceLabel: "Local UI preview · AP Biology"),
        client: MaterialChatPreviewClient(), userID: { "local-ui-preview" }, observeAuth: false, consent: { _ in })
    var body: some View { MaterialChatView(previewStore: store) }
}

private actor MaterialChatPreviewClient: MaterialChatCalling {
    private var attempts = 0
    func call(_ request: MaterialChatRequest) async throws -> Any {
        attempts += 1
        try await Task.sleep(nanoseconds: 200_000_000)
        if attempts == 1 { throw URLError(.notConnectedToInternet) }
        let answer = attempts == 2
            ? "Local preview reply: Card 1 says that water moves toward lower water potential. With equal initial pressure, adding sucrose lowers the solution’s water potential, so water initially moves toward that side. Which side would gain water if its sucrose concentration were higher?"
            : "Local preview follow-up: The selected card assumes the membrane passes water but not sucrose. Try tracing the movement of water while the sucrose stays on its original side."
        return ["info": ["content": answer]]
    }
}
#endif
