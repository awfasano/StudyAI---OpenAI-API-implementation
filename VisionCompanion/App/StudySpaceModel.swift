import Foundation
import Observation
import StudySpatialCore

@MainActor @Observable
final class StudySpaceModel {
    var lesson: SpatialLesson = .biology
    var meiosisStage: MeiosisStage = .beforeReplication
    var flipShortPair = false
    var time = 0.0
    var historyID = HistoryLesson.events[0].id
    var comparisonID: String?
    var rotation = 0.0
    var selectedObject: String?
    var volumeIsOpen = false

    var historyEvent: HistoryEvent {
        HistoryLesson.events.first { $0.id == historyID } ?? HistoryLesson.events[0]
    }
    var comparisonEvent: HistoryEvent? {
        HistoryLesson.events.first { $0.id == comparisonID }
    }
    var sceneSignature: String {
        switch lesson {
        case .biology: return "biology:\(meiosisStage.rawValue):\(flipShortPair)"
        case .calculus: return "calculus:\(time)"
        case .history: return "history:\(historyID):\(comparisonID ?? "")"
        }
    }
    var stateDescription: String {
        switch lesson {
        case .biology:
            return "\(meiosisStage.title). \(meiosisStage.cellCount) cell\(meiosisStage.cellCount == 1 ? "" : "s"). Each: \(meiosisStage.chromosomesPerCell) chromosomes, \(meiosisStage.chromatidsPerCell) chromatids; \(meiosisStage.ploidy), \(meiosisStage.dnaContent)."
        case .calculus:
            return String(format: "Time %.1f minutes. Net rate %.1f liters per minute. Change %+.2f liters. Amount %.2f liters.", time, CalculusLesson.rate(at: time), CalculusLesson.netChange(at: time), CalculusLesson.amount(at: time))
        case .history:
            return "\(historyEvent.dateRange): \(historyEvent.title). \(historyEvent.change) \(historyEvent.limitation)"
        }
    }
    func reset() {
        meiosisStage = .beforeReplication
        flipShortPair = false
        time = 0
        historyID = HistoryLesson.events[0].id
        comparisonID = nil
        rotation = 0
        selectedObject = nil
    }
    func stepBiology(_ offset: Int) {
        let stages = MeiosisStage.allCases
        guard let index = stages.firstIndex(of: meiosisStage) else { return }
        meiosisStage = stages[min(max(index + offset, 0), stages.count - 1)]
        selectedObject = nil
    }
}

/// Only anonymous public material is stored here. No accounts or private study data.
@MainActor
protocol SpatialLibraryFetching {
    func fetchManifest() async throws -> StudyManifest
    func fetchPack(summary: StudyPackSummary) async throws -> StudyPack
}

extension PublicLibraryClient: SpatialLibraryFetching {}

@MainActor @Observable
final class SpatialLibraryStore {
    var manifest: StudyManifest?
    var openedPacks: [StudyPack] = []
    var isRefreshing = false
    var openingID: String?
    var status: String?
    var isOffline = false
    var lastOpenWasOffline = false
    private let client: any SpatialLibraryFetching
    private let cache: PublicLibraryCache
    private var requestGeneration = 0
    private var activeOpen: UUID?

    init(client: any SpatialLibraryFetching = PublicLibraryClient(), cache: PublicLibraryCache = PublicLibraryCache()) {
        self.client = client
        self.cache = cache
        do {
            if let snapshot = try cache.load() {
                manifest = snapshot.manifest
                openedPacks = snapshot.packs
                isOffline = true
                status = "Saved public collection. Refresh to check for new editions."
            }
        } catch {
            status = "The saved collection could not be read. Refresh to download it again."
        }
    }
    func refresh() async {
        guard !isRefreshing, !Task.isCancelled else { return }
        isRefreshing = true
        requestGeneration += 1
        let generation = requestGeneration
        activeOpen = nil
        openingID = nil
        defer { if generation == requestGeneration { isRefreshing = false } }
        do {
            let current = try await client.fetchManifest()
            guard generation == requestGeneration, !Task.isCancelled else { return }
            try current.validate()
            if let previous = manifest, current.version != 0,
               current.version < previous.version || (current.version == previous.version && current != previous) {
                throw PublicLibraryError.invalidResponse
            }
            manifest = current
            openedPacks.removeAll { pack in !current.packs.contains(pack.catalogSummary) }
            isOffline = false
            status = nil
            persist()
        } catch is CancellationError { return }
        catch {
            guard generation == requestGeneration, !Task.isCancelled else { return }
            if (error as? PublicLibraryError)?.isConnectivityFailure == true {
                isOffline = manifest != nil
                status = manifest == nil ? "The collection is unavailable. The three spatial lessons still work offline." : "Offline: showing the saved collection. Only previously opened packs are available."
            } else {
                manifest = nil
                openedPacks = []
                isOffline = false
                status = error.localizedDescription
                try? cache.clear()
            }
        }
    }
    func open(_ summary: StudyPackSummary) async throws -> StudyPack {
        try Task.checkCancellation()
        guard !isRefreshing, manifest?.packs.contains(summary) == true else { throw PublicLibraryError.notCurrent }
        let generation = requestGeneration
        let token = UUID()
        activeOpen = token
        openingID = summary.id
        defer {
            if activeOpen == token {
                openingID = nil
                activeOpen = nil
            }
        }
        do {
            let pack = try await client.fetchPack(summary: summary)
            try Task.checkCancellation()
            guard activeOpen == token, generation == requestGeneration else { throw CancellationError() }
            guard manifest?.packs.contains(summary) == true else { throw PublicLibraryError.notCurrent }
            try pack.validate(matching: summary)
            lastOpenWasOffline = false
            remember(pack)
            return pack
        } catch is CancellationError { throw CancellationError() }
        catch {
            try Task.checkCancellation()
            guard activeOpen == token, generation == requestGeneration else { throw CancellationError() }
            if (error as? PublicLibraryError)?.isConnectivityFailure == true,
               manifest?.packs.contains(summary) == true,
               let saved = openedPacks.first(where: { $0.catalogSummary == summary }) {
                lastOpenWasOffline = true
                remember(saved)
                return saved
            }
            if (error as? PublicLibraryError)?.isConnectivityFailure != true {
                openedPacks.removeAll { $0.id == summary.id }
                persist()
            }
            throw error
        }
    }
    private func remember(_ pack: StudyPack) {
        openedPacks.removeAll { $0.id == pack.id }
        openedPacks.append(pack)
        openedPacks = Array(openedPacks.suffix(20))
        persist()
    }
    private func persist() {
        guard let manifest else { return }
        do { try cache.save(PublicLibrarySnapshot(manifest: manifest, packs: openedPacks)) }
        catch { status = "The collection could not be saved. Offline copies may be unavailable." }
    }
}

extension HistoryEvent {
    var dateRange: String { endYear.map { "\(year)–\($0)" } ?? String(year) }
}
