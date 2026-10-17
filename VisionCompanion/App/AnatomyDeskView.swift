import SwiftUI
import StudySpatialCore

extension AnatomySystem {
    var tint: Color {
        switch self {
        case .all: .mint
        case .nervous: .purple
        case .respiratory: .cyan
        case .cardiovascular: .pink
        case .digestive: .orange
        case .urinary: .yellow
        }
    }
}

struct AnatomyDeskView: View {
    @Environment(AnatomyState.self) private var model
    @Environment(AnatomyPractice.self) private var practice
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var route: String? = DebugStartup.value("screen") == "practice" ? "practice" : (DebugStartup.value("system") ?? "all")
    @State private var appliedStartup = false

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 7) {
                    Label("Anatomy Space", systemImage: "figure.stand")
                        .font(.title.bold())
                    Text("Get to know your inner world.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }.padding(.horizontal, 20).padding(.top, 25)
                List(selection: $route) {
                    Section("Explore by system") {
                        ForEach(AnatomySystem.allCases) { system in
                            NavigationLink(value: system.rawValue) {
                                Label {
                                    Text(system.title).foregroundStyle(.primary)
                                } icon: {
                                    Image(systemName: system.symbol).foregroundStyle(system.tint)
                                }.padding(.vertical, 7)
                            }
                        }
                    }
                    Section("Make it stick") {
                        NavigationLink(value: "practice") {
                            Label("Practice & review", systemImage: "checkmark.seal").padding(.vertical, 7)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Label("Small discoveries, every day", systemImage: "sparkles").font(.subheadline.bold())
                    Text("\(AnatomyPart.allCases.count) structures · 5 systems")
                    Text("\(practice.learnedCount) of \(AnatomyCatalog.questions.count) checks answered correctly")
                    if !practice.missedIDs.isEmpty {
                        Button("Review \(practice.missedIDs.count) missed") {
                            practice.startReview(); route = "practice"
                        }.buttonStyle(.bordered)
                    }
                    Text("Practice is saved on this device.").font(.caption2)
                }.font(.caption).foregroundStyle(.secondary).padding(20)
            }
            .navigationSplitViewColumnWidth(min: 240, ideal: 265, max: 285)
        } detail: {
            if route == "practice" {
                AnatomyPracticeView { part in
                    model.select(part); route = model.system.rawValue
                }
            } else {
                AnatomyExplorerView()
            }
        }
        .onChange(of: route) { _, value in
            if let value, let system = AnatomySystem(rawValue: value) {
                model.system = system
                model.isolateSelection = false
            }
        }
        .onChange(of: model.system) { _, value in
            if route != "practice" { route = value.rawValue }
        }
        .task {
            guard !appliedStartup else { return }; appliedStartup = true
            if route != "practice" { route = model.system.rawValue }
            if DebugStartup.value("volume") == "true" { openWindow(id: "spatial-lab", value: "main") }
            if DebugStartup.value("volume") == "false" { dismissWindow(id: "spatial-lab") }
        }
    }
}

private struct AnatomyExplorerView: View {
    @Environment(AnatomyState.self) private var model
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("EXPLORE · CONNECT · REMEMBER").font(.caption.bold()).tracking(2).foregroundStyle(.mint)
                        Text("A closer look inside").font(.largeTitle.bold())
                        Text("Choose a structure. See where it belongs and what it does.").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label("Schematic 3D", systemImage: "cube.transparent")
                        .font(.caption.bold()).padding(10).background(.mint.opacity(0.12), in: Capsule())
                }
                HStack(alignment: .top, spacing: 22) {
                    VStack(spacing: 14) {
                        AnatomySceneView(isVolume: false).frame(height: 400).accessibilityHidden(true)
                        HStack(spacing: 10) {
                            Button { model.rotate(by: -30) } label: { Label("Left", systemImage: "rotate.left") }
                                .accessibilityLabel("Rotate body left thirty degrees")
                            Button { model.rotate(by: 30) } label: { Label("Right", systemImage: "rotate.right") }
                                .accessibilityLabel("Rotate body right thirty degrees")
                            Button("Front") { model.rotation = 0 }
                            Button("Back") { model.rotation = 180 }
                        }.buttonStyle(.bordered).font(.caption)
                        HStack {
                            Toggle("Labels", isOn: $model.showLabels)
                            Toggle("Isolate", isOn: $model.isolateSelection)
                                .accessibilityLabel("Show only \(model.selectedPart.name)")
                        }.font(.subheadline)
                        Button {
                            openWindow(id: "spatial-lab", value: "main")
                        } label: {
                            Label(model.volumeIsOpen ? "Bring anatomy model forward" : "Open model in your space", systemImage: "cube.transparent")
                                .frame(maxWidth: .infinity).padding(.vertical, 5)
                        }.buttonStyle(.borderedProminent).tint(.mint)
                        Text("Left and right refer to the person's body. In front view, their left is on your right.")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 18) {
                        Picker("Selected structure", selection: Binding(get: { model.selectedPart }, set: { model.select($0) })) {
                            ForEach(AnatomyPart.allCases.filter { model.system == .all || $0.system == model.system }) { part in
                                Text(part.name).tag(part)
                            }
                        }.pickerStyle(.menu)
                        partDetails
                    }
                    .padding(22).frame(width: 330, alignment: .leading)
                    .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 26))
                }
                Text(AnatomyCatalog.modelNote).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                DisclosureGroup("Learning sources") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(AnatomyCatalog.sources) { source in
                            Link(source.title, destination: source.url).font(.caption)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
                }.font(.subheadline)
            }.padding(28)
        }
    }
    private var partDetails: some View {
        let part = model.selectedPart
        return VStack(alignment: .leading, spacing: 16) {
            Label(part.system.title.uppercased(), systemImage: part.system.symbol)
                .font(.caption.bold()).foregroundStyle(part.system.tint)
            Text(part.name).font(.title.bold()).fixedSize(horizontal: false, vertical: true)
            fact("FIND IT", text: part.location)
            fact("ITS JOB", text: part.function)
            fact("THE CONNECTION", text: part.connection)
            Text(part.fact).font(.subheadline).fixedSize(horizontal: false, vertical: true).padding(14)
                .background(part.system.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            ForEach(AnatomyCatalog.sources.filter { part.sourceIDs.contains($0.id) }) { source in
                Link(destination: source.url) {
                    Label("Read: \(source.title)", systemImage: "book.closed")
                        .font(.caption).multilineTextAlignment(.leading)
                }
            }
        }
    }
    private func fact(_ title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption2.bold()).tracking(1).foregroundStyle(.mint)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct AnatomyPracticeView: View {
    @Environment(AnatomyPractice.self) private var practice
    let explore: (AnatomyPart) -> Void
    var body: some View {
        let question = practice.current
        let answer = practice.answers[question.id]
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(practice.isReview ? "A SECOND LOOK" : "MAKE IT STICK").font(.caption.bold()).tracking(2).foregroundStyle(.mint)
                        Text(practice.isReview ? "Fix your weak spots" : "What do you remember?").font(.largeTitle.bold())
                        Text("Your answers and place are saved on this device.").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(practice.correctCount) / \(practice.questions.count) correct").font(.headline).padding(12)
                        .background(.mint.opacity(0.1), in: Capsule())
                }
                if let notice = practice.restorationNotice { Text(notice).font(.caption).foregroundStyle(.orange) }
                HStack {
                    Text("Question \(practice.index + 1) of \(practice.questions.count)").font(.subheadline.bold())
                    Spacer()
                    Text("\(practice.completedCount) answered").font(.subheadline).foregroundStyle(.secondary)
                }
                ProgressView(value: Double(practice.completedCount), total: Double(practice.questions.count)).tint(.mint)
                if practice.isComplete {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Round complete", systemImage: "checkmark.seal.fill").font(.title2.bold()).foregroundStyle(.mint)
                        Text(practice.missedIDs.isEmpty ? "No missed questions are waiting for review. Come back for another round." : "You have \(practice.missedIDs.count) questions to revisit. Try them again when you're ready.")
                        roundButtons
                    }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.mint.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
                }
                Text(question.prompt).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
                ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                    Button { practice.answer(index) } label: {
                        HStack(alignment: .top, spacing: 14) {
                            Text(String(UnicodeScalar(65 + index)!)).font(.headline).frame(width: 28)
                            Text(option).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                            if answer != nil, index == question.correctIndex {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.mint)
                            } else if answer == index {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.orange)
                            }
                        }.padding(13)
                    }.buttonStyle(.bordered).disabled(answer != nil)
                        .accessibilityLabel("\(option)\(answer != nil && index == question.correctIndex ? ", correct answer" : "")\(answer == index ? ", your answer" : "")")
                }
                if let answer {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(answer == question.correctIndex ? "You've got it" : "Here's the connection", systemImage: answer == question.correctIndex ? "checkmark.circle" : "lightbulb")
                            .font(.headline).foregroundStyle(answer == question.correctIndex ? .mint : .orange)
                        Text(question.explanation).fixedSize(horizontal: false, vertical: true)
                        Button { explore(question.part) } label: { Label("Explore \(question.part.name)", systemImage: "cube.transparent") }
                            .buttonStyle(.bordered)
                    }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 22))
                }
                HStack {
                    Button { practice.move(-1) } label: { Label("Previous", systemImage: "chevron.left") }.disabled(practice.index == 0)
                    Spacer()
                    if practice.index == practice.questions.count - 1 && !practice.isComplete {
                        Button("Find unanswered") { practice.findUnanswered() }
                    } else {
                        Button { practice.move(1) } label: { Label("Next", systemImage: "chevron.right") }
                            .disabled(practice.index == practice.questions.count - 1)
                    }
                }.buttonStyle(.bordered)
                if !practice.isComplete {
                    Divider()
                    roundButtons
                }
                Text("Starting a round replaces the current attempt. Your latest results stay available for review.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(30)
        }.id(question.id)
    }
    private var roundButtons: some View {
        HStack {
            Button("Start full round") { practice.startAll() }
            Button("Review missed (\(practice.missedIDs.count))") { practice.startReview() }
                .disabled(practice.missedIDs.isEmpty)
        }.buttonStyle(.bordered)
    }
}
