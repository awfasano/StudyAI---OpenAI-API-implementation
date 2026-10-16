import SwiftUI
import StudySpatialCore

@main
struct AIcademyVisionApp: App {
    @State private var model = DebugStartup.model()
    @State private var library = SpatialLibraryStore()

    var body: some Scene {
        WindowGroup(id: "study-desk") {
            StudyDeskView()
                .environment(model)
                .environment(library)
                .frame(minWidth: 1000, minHeight: 700)
        }
        .defaultSize(width: 1160, height: 820)

        WindowGroup(id: "spatial-lab", for: String.self) { _ in
            SpatialLabVolume()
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
