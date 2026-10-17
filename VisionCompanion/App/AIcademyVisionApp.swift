import SwiftUI
import StudySpatialCore

@main
struct AnatomySpaceApp: App {
    @State private var model = AnatomyStartup.model()
    @State private var practice = AnatomyPractice()

    var body: some Scene {
        WindowGroup(id: "study-desk") {
            AnatomyDeskView()
                .environment(model)
                .environment(practice)
                .frame(minWidth: 1000, minHeight: 700)
        }
        .defaultSize(width: 1160, height: 820)

        WindowGroup(id: "spatial-lab", for: String.self) { _ in
            AnatomyVolumeView()
                .environment(model)
        }
        .windowStyle(.volumetric)
        .defaultWindowPlacement { _, context in
            if let desk = context.windows.first(where: { $0.id == "study-desk" }) {
                return WindowPlacement(.trailing(desk))
            }
            return WindowPlacement()
        }
        .defaultSize(width: 1.1, height: 0.8, depth: 0.65, in: .meters)
    }
}

@MainActor
private enum AnatomyStartup {
    static func model() -> AnatomyState {
        let model = AnatomyState()
        if let raw = DebugStartup.value("system"), let system = AnatomySystem(rawValue: raw) { model.system = system }
        if let raw = DebugStartup.value("part"), let part = AnatomyPart(rawValue: raw) { model.select(part) }
        if let raw = DebugStartup.value("rotation"), let rotation = Double(raw), rotation.isFinite { model.rotate(by: rotation) }
        if DebugStartup.value("isolate") == "true" { model.isolateSelection = true }
        return model
    }
}
