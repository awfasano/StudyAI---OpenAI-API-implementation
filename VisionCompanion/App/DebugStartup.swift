import Foundation
import StudySpatialCore

/// Reproducible simulator review states. Release builds ignore all preview arguments.
@MainActor
enum DebugStartup {
    static func value(_ key: String) -> String? {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.first { $0.hasPrefix("--\(key)=") }?.split(separator: "=", maxSplits: 1).last.map(String.init)
        #else
        return nil
        #endif
    }
    static var destination: String {
        if value("screen") == "library" { return "library" }
        return SpatialLesson(rawValue: value("lesson") ?? "")?.rawValue ?? SpatialLesson.biology.rawValue
    }
    static var openVolume: Bool { value("volume") == "true" }
    static var openRelatedPack: Bool { value("pack") == "true" }
    static func model() -> StudySpaceModel {
        let model = StudySpaceModel()
        if let value = value("lesson"), let lesson = SpatialLesson(rawValue: value) { model.lesson = lesson }
        if let value = value("stage"), let stage = MeiosisStage(rawValue: value) { model.meiosisStage = stage }
        if let value = value("time"), let time = Double(value) { model.time = CalculusLesson.boundedTime(time) }
        if let value = value("history"), HistoryLesson.events.contains(where: { $0.id == value }) { model.historyID = value }
        if let value = value("compare"), HistoryLesson.events.contains(where: { $0.id == value }), value != model.historyID { model.comparisonID = value }
        return model
    }
}
