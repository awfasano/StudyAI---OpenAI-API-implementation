import SwiftUI
import StudySpatialCore

extension SpatialLesson {
    var symbol: String {
        switch self { case .biology: "leaf.fill"; case .calculus: "function"; case .history: "clock.arrow.circlepath" }
    }
    var accent: Color {
        switch self { case .biology: .mint; case .calculus: .cyan; case .history: .orange }
    }
}

struct StudyDeskView: View {
    @Environment(StudySpaceModel.self) private var model
    @Environment(SpatialLibraryStore.self) private var library
    @State private var destination: String? = DebugStartup.destination

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 12) {
                Label("AIcademy", systemImage: "sparkles")
                    .font(.largeTitle.bold()).padding(.horizontal, 20).padding(.top, 24)
                Text("A little more room to think.")
                    .font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 20)
                List(selection: $destination) {
                    Section("Spatial lessons") {
                        ForEach(SpatialLesson.allCases) { lesson in
                            NavigationLink(value: lesson.rawValue) {
                                Label(lesson.courseTitle, systemImage: lesson.symbol)
                                    .padding(.vertical, 8)
                            }
                        }
                    }
                    Section("Keep studying") {
                        NavigationLink(value: "library") {
                            Label("Study pack library", systemImage: "rectangle.stack.fill").padding(.vertical, 8)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Label("Made for curious minds", systemImage: "brain.head.profile").font(.subheadline.bold())
                    Text("Explore a model. Try a question. Connect it to your notes.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if let manifest = library.manifest {
                        Text("\(manifest.packs.count) public study packs\(library.isOffline ? " · saved" : "")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(20)
            }
            .navigationSplitViewColumnWidth(min: 235, ideal: 255, max: 280)
        } detail: {
            if destination == "library" { PublicLibraryBrowser() }
            else { LessonDetailView() }
        }
        .onChange(of: destination) { _, value in
            if let value, let lesson = SpatialLesson(rawValue: value) {
                model.lesson = lesson
                model.rotation = 0
                model.selectedObject = nil
            }
        }
        .task { await library.refresh() }
    }
}

struct LessonDetailView: View {
    @Environment(StudySpaceModel.self) private var model
    @Environment(SpatialLibraryStore.self) private var library
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var selectedPack: StudyPack?
    @State private var packError: String?
    @State private var hasAppliedDebugStartup = false
    @State private var openTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .top, spacing: 18) {
                    Image(systemName: model.lesson.symbol).font(.system(size: 32))
                        .foregroundStyle(model.lesson.accent).frame(width: 68, height: 68)
                        .background(model.lesson.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 22))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(model.lesson.courseTitle.uppercased()).font(.caption.bold()).tracking(2).foregroundStyle(model.lesson.accent)
                        Text(model.lesson.title).font(.largeTitle.bold())
                        Text(model.lesson.subtitle).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                Text(model.lesson.overview).font(.title3).fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .top, spacing: 20) {
                    VStack(spacing: 12) {
                        // RealityKit content can extend in front of a presented sheet.
                        // Remove the desk preview while its study reader is open.
                        Group {
                            if selectedPack == nil { SpatialModelView(isVolume: false) }
                            else { Color.clear }
                        }
                        .frame(height: 300)
                        .accessibilityHidden(true)
                        Text("MODEL PREVIEW").font(.caption2.bold()).tracking(2).foregroundStyle(.secondary)
                        Button {
                            openWindow(id: "spatial-lab", value: "main")
                        } label: {
                            Label(model.volumeIsOpen ? "Bring spatial model forward" : "Open spatial model", systemImage: "cube.transparent")
                                .frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent).tint(model.lesson.accent)
                        Text("Move the model beside your notes. Use these controls or select objects in space.")
                            .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }.frame(maxWidth: .infinity)
                    LessonControls().frame(width: 330)
                }
                Text(model.lesson.modelNote).font(.footnote).foregroundStyle(.secondary)
                Divider()
                VStack(alignment: .leading, spacing: 12) {
                    Label("Make it click", systemImage: "lightbulb.fill").font(.title2.bold()).foregroundStyle(model.lesson.accent)
                    ForEach(model.lesson.checks) { check in
                        ConceptCheckView(check: check).id(check.id)
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Label("Take the idea further", systemImage: "rectangle.stack").font(.title2.bold())
                    Text("Open the matching guide, flashcards, and practice questions from the shared AIcademy collection.")
                        .foregroundStyle(.secondary)
                    Button {
                        openTask?.cancel()
                        openTask = Task { await openRelatedPack() }
                    } label: {
                        Label(library.openingID == model.lesson.sourcePackID ? "Opening pack…" : "Practice this pack", systemImage: "arrow.up.right.square")
                    }.buttonStyle(.bordered).disabled(library.openingID != nil || library.isRefreshing)
                    if let packError { Text(packError).font(.footnote).foregroundStyle(.orange) }
                    if let status = library.status { Text(status).font(.footnote).foregroundStyle(.secondary) }
                }
            }.padding(32)
        }
        .sheet(item: $selectedPack) { pack in StudyPackReader(pack: pack) }
        .onChange(of: model.lesson) { _, _ in
            openTask?.cancel()
            packError = nil
        }
        .onDisappear { openTask?.cancel() }
        .task {
            guard !hasAppliedDebugStartup else { return }
            hasAppliedDebugStartup = true
            if DebugStartup.openVolume { openWindow(id: "spatial-lab", value: "main") }
            if DebugStartup.value("volume") == "false" { dismissWindow(id: "spatial-lab") }
            if DebugStartup.openRelatedPack {
                // Wait for the normal parent refresh instead of issuing a duplicate request.
                while library.isRefreshing {
                    do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                }
                await openRelatedPack()
            }
        }
    }

    private func openRelatedPack() async {
        let requestedID = model.lesson.sourcePackID
        packError = nil
        if library.manifest == nil { await library.refresh() }
        guard let summary = library.manifest?.packs.first(where: { $0.id == requestedID }) else {
            packError = "This pack is not in the available collection. Refresh the study pack library and try again."
            return
        }
        do {
            let pack = try await library.open(summary)
            if !Task.isCancelled, model.lesson.sourcePackID == requestedID { selectedPack = pack }
        } catch is CancellationError { }
        catch { packError = error.localizedDescription }
    }
}

struct ConceptCheckView: View {
    let check: ConceptCheck
    @State private var selection: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(check.prompt).font(.headline)
            ForEach(Array(check.options.enumerated()), id: \.offset) { index, option in
                Button {
                    selection = index
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: selection == index ? "checkmark.circle.fill" : "circle")
                        Text(option).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }.padding(6)
                }.buttonStyle(.bordered).disabled(selection != nil)
            }
            if let selection {
                Label(selection == check.correctOptionIndex ? "You’ve got it" : "Let’s connect the idea", systemImage: selection == check.correctOptionIndex ? "checkmark.seal.fill" : "lightbulb")
                    .font(.headline).foregroundStyle(selection == check.correctOptionIndex ? .mint : .orange)
                Text(check.explanation).fixedSize(horizontal: false, vertical: true)
                Button("Try again") { self.selection = nil }.buttonStyle(.borderless)
            }
        }.padding(18).background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20))
    }
}
