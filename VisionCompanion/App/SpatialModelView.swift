import SwiftUI
import RealityKit
import StudySpatialCore
import UIKit

struct SpatialLabVolume: View {
    @Environment(StudySpaceModel.self) private var model
    var body: some View {
        SpatialModelView(isVolume: true)
            .onAppear { model.volumeIsOpen = true }
            .onDisappear { model.volumeIsOpen = false }
    }
}

/// Geometry is authored locally and linked to reviewed packs, never inferred from arbitrary text.
struct SpatialModelView: View {
    @Environment(StudySpaceModel.self) private var model
    let isVolume: Bool

    var body: some View {
        GeometryReader3D { geometry in
            RealityView { content, attachments in
                let root = Entity()
                root.name = "scene-root"
                content.add(root)
                if isVolume, let controls = attachments.entity(for: "controls") { content.add(controls) }
            } update: { content, attachments in
                guard let root = content.entities.first(where: { $0.name.hasPrefix("scene-root") }) else { return }
                let signature = "scene-root:" + model.sceneSignature
                if root.name != signature {
                    root.children.removeAll()
                    root.addChild(LabGeometry.make(model: model))
                    let board = ModelEntity(mesh: .generateBox(size: [1.14, 0.80, 0.012], cornerRadius: 0.035), materials: [UnlitMaterial(color: UIColor(red: 0.035, green: 0.075, blue: 0.12, alpha: 1))])
                    board.position = [0, -0.02, -0.08]
                    root.addChild(board)
                    root.name = signature
                }
                let bounds = content.convert(geometry.frame(in: .local), from: .local, to: .scene)
                // Reserve space for attached controls and leave padding for rotation.
                let factor = min(bounds.extents.x / 1.15, bounds.extents.y / (isVolume ? 0.93 : 0.78)) * (isVolume ? 0.82 : 0.65)
                root.scale = SIMD3(repeating: max(0.01, factor))
                // Root entities use the RealityView's center, while scene bounds may
                // acquire a depth offset as a volume opens. Use extents for sizing only.
                root.position = isVolume ? SIMD3(0, 0.055, 0) : .zero
                root.orientation = simd_quatf(angle: Float(model.rotation) * .pi / 180, axis: [0, 1, 0])
                if isVolume, let controls = attachments.entity(for: "controls") {
                    if !content.entities.contains(where: { $0 === controls }) { content.add(controls) }
                    controls.position = SIMD3(0, -bounds.extents.y * 0.31, bounds.extents.z * 0.2)
                }
            } attachments: {
                Attachment(id: "controls") {
                    VolumeControls().environment(model)
                }
            }
            .gesture(SpatialTapGesture().targetedToAnyEntity().onEnded { value in
                let name = value.entity.name
                if name.hasPrefix("history:") {
                    model.historyID = String(name.dropFirst("history:".count))
                    if model.comparisonID == model.historyID { model.comparisonID = nil }
                } else if name.hasPrefix("chromosome:") {
                    model.selectedObject = String(name.dropFirst("chromosome:".count))
                }
            })
        }
    }
}

private struct VolumeControls: View {
    @Environment(StudySpaceModel.self) private var model
    var body: some View {
        @Bindable var model = model
        VStack(spacing: 8) {
            Text(model.lesson.title).font(.headline)
            HStack(spacing: 14) {
                switch model.lesson {
                case .biology:
                    Button { model.stepBiology(-1) } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Previous meiosis stage")
                        .disabled(model.meiosisStage == .beforeReplication)
                    Text(model.meiosisStage.title).frame(minWidth: 210)
                    Button { model.stepBiology(1) } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Next meiosis stage")
                        .disabled(model.meiosisStage == .divisionTwo)
                case .calculus:
                    Text("Time")
                    Slider(value: $model.time, in: 0...3, step: 0.1).frame(width: 220).accessibilityLabel("Time in minutes")
                    Text(String(format: "%.1f min", model.time)).monospacedDigit()
                case .history:
                    ForEach(HistoryLesson.events) { event in
                        Button(String(event.year)) { model.historyID = event.id }
                            .tint(model.historyID == event.id ? .orange : .white)
                            .accessibilityLabel("\(event.dateRange), \(event.title)")
                    }
                }
                Divider().frame(height: 24)
                Button { model.rotation = max(-50, model.rotation - 15) } label: { Image(systemName: "rotate.left") }.accessibilityLabel("Rotate model left")
                Button { model.rotation = min(50, model.rotation + 15) } label: { Image(systemName: "rotate.right") }.accessibilityLabel("Rotate model right")
                Button("Reset") { model.reset() }
            }.buttonStyle(.bordered)
            Text(model.stateDescription).font(.caption).foregroundStyle(.secondary).frame(maxWidth: 650)
        }.padding(18).glassBackgroundEffect()
    }
}

@MainActor
private enum LabGeometry {
    static let teal = UIColor(red: 0.2, green: 0.93, blue: 0.77, alpha: 1)
    static let coral = UIColor(red: 1, green: 0.45, blue: 0.42, alpha: 1)
    static let blue = UIColor(red: 0.25, green: 0.74, blue: 1, alpha: 1)
    static let gold = UIColor(red: 1, green: 0.75, blue: 0.3, alpha: 1)

    static func make(model: StudySpaceModel) -> Entity {
        switch model.lesson {
        case .biology: biology(stage: model.meiosisStage, flipped: model.flipShortPair)
        case .calculus: calculus(time: model.time)
        case .history: history(selected: model.historyID, comparison: model.comparisonID)
        }
    }

    static func biology(stage: MeiosisStage, flipped: Bool) -> Entity {
        let root = Entity()
        label("2n = 4  •  simplified model", at: [0, 0.32, 0], size: 0.025, color: .white, to: root)
        let centers: [SIMD3<Float>]
        switch stage {
        case .beforeReplication, .afterReplication: centers = [[0, -0.015, 0]]
        case .divisionOne: centers = [[-0.25, -0.015, 0], [0.25, -0.015, 0]]
        case .divisionTwo: centers = [[-0.27, 0.13, 0], [0.27, 0.13, 0], [-0.27, -0.17, 0], [0.27, -0.17, 0]]
        }
        let duplicated = stage == .afterReplication || stage == .divisionOne
        for (index, center) in centers.enumerated() {
            let radius: Float = centers.count == 1 ? 0.235 : (centers.count == 2 ? 0.19 : 0.135)
            ring(center: center, radius: radius, color: teal.withAlphaComponent(0.4), to: root)
            let owners: [(pair: Int, parent: Int)]
            if centers.count == 1 {
                owners = [(1, 0), (1, 1), (2, 0), (2, 1)]
            } else {
                // Products 1/3 descend from the first cell of division I; 2/4 from the other.
                let parent = index % 2
                owners = [(1, parent), (2, flipped ? 1 - parent : parent)]
            }
            for (i, chromosome) in owners.enumerated() {
                let x: Float = owners.count == 4 ? Float(i % 2) * 0.17 - 0.085 : Float(i) * 0.12 - 0.06
                let y: Float = owners.count == 4 ? (i < 2 ? 0.085 : -0.085) : 0.02
                let length: Float = chromosome.pair == 1 ? 0.105 : 0.070
                let position = center + [x, y, 0.02]
                let color = chromosome.parent == 0 ? teal : coral
                let tag = "Pair \(chromosome.pair), parent \(chromosome.parent == 0 ? "A" : "B"), \(duplicated ? "duplicated" : "unduplicated") chromosome"
                chromosomeModel(at: position, length: length, duplicated: duplicated, color: color, tag: tag, to: root)
                label("\(chromosome.pair)\(chromosome.parent == 0 ? "A" : "B")", at: position + [0, -length * 0.68, 0.01], size: 0.018, color: color, to: root)
            }
            let caption = "Cell \(index + 1) • \(stage.chromosomesPerCell) chromosomes"
            label(caption, at: center + [0, -radius - 0.026, 0.015], size: 0.016, color: .white, to: root)
        }
        label("A: teal   B: coral  |  long: pair 1   short: pair 2", at: [0, -0.37, 0.02], size: 0.018, color: .lightGray, to: root)
        return root
    }

    static func chromosomeModel(at center: SIMD3<Float>, length: Float, duplicated: Bool, color: UIColor, tag: String, to root: Entity) {
        let offsets: [Float] = duplicated ? [-0.012, 0.012] : [0]
        for offset in offsets {
            let rod = ModelEntity(mesh: .generateBox(size: [0.018, length, 0.018], cornerRadius: 0.008), materials: [UnlitMaterial(color: color)])
            rod.position = center + [offset, 0, 0]
            rod.name = "chromosome:" + tag
            rod.components.set(InputTargetComponent())
            rod.components.set(HoverEffectComponent())
            rod.generateCollisionShapes(recursive: false)
            root.addChild(rod)
        }
        // The connection marks one replicated chromosome, not two separate chromosomes.
        if duplicated { line(from: center + [-0.018, 0, 0.002], to: center + [0.018, 0, 0.002], thickness: 0.011, color: .white, root: root) }
    }

    static func calculus(time: Double) -> Entity {
        let root = Entity()
        let t = CalculusLesson.boundedTime(time)
        let origin: SIMD3<Float> = [-0.45, -0.04, 0]
        func point(_ x: Double, _ y: Double) -> SIMD3<Float> { origin + [Float(x) * 0.2, Float(y) * 0.055, 0] }
        label("RATE → CHANGE → AMOUNT", at: [0, 0.32, 0], size: 0.026, color: .white, to: root)
        line(from: point(0, -2.4), to: point(0, 4.5), thickness: 0.003, color: .lightGray, root: root)
        line(from: point(0, 0), to: point(3.15, 0), thickness: 0.003, color: .lightGray, root: root)
        line(from: point(0, 4), to: point(3, -2), thickness: 0.009, color: blue, root: root)
        for tick in 0...3 {
            let p = point(Double(tick), 0)
            line(from: p + [0, -0.008, 0], to: p + [0, 0.008, 0], thickness: 0.003, color: .white, root: root)
            label("\(tick)", at: p + [0, -0.025, 0.01], size: 0.019, color: .white, to: root)
        }
        for tick in [-2, 2, 4] { label("\(tick)", at: point(0, Double(tick)) + [-0.025, 0, 0], size: 0.018, color: .white, to: root) }
        label("Net rate (L/min)", at: [-0.35, 0.25, 0], size: 0.019, color: blue, to: root)
        label("Time (min)", at: [0.07, -0.10, 0.01], size: 0.018, color: .white, to: root)
        // Exact triangular/trapezoidal area; no rectangles masquerading as exact integrals.
        fillArea(from: 0, to: min(t, 2), color: teal.withAlphaComponent(0.55), point: point, root: root)
        if t > 2 { fillArea(from: 2, to: t, color: coral.withAlphaComponent(0.6), point: point, root: root) }
        let selected = ModelEntity(mesh: .generateSphere(radius: 0.017), materials: [UnlitMaterial(color: .white)])
        selected.position = point(t, CalculusLesson.rate(at: t)) + [0, 0, 0.012]; root.addChild(selected)
        line(from: point(t, 0), to: point(t, CalculusLesson.rate(at: t)), thickness: 0.004, color: .white, root: root)
        label(String(format: "+ area %.2f L", CalculusLesson.positiveArea(to: t)), at: [-0.32, -0.24, 0], size: 0.021, color: teal, to: root)
        label(String(format: "− area %.2f L", abs(CalculusLesson.negativeArea(to: t))), at: [-0.02, -0.24, 0], size: 0.021, color: coral, to: root)
        label(String(format: "Net change: %+.2f L", CalculusLesson.netChange(at: t)), at: [-0.16, -0.29, 0], size: 0.022, color: .white, to: root)

        let tankX: Float = 0.38
        let waterHeight = Float(CalculusLesson.amount(at: t) / 30) * 0.38
        let water = ModelEntity(mesh: .generateBox(size: [0.17, waterHeight, 0.15], cornerRadius: 0.012), materials: [UnlitMaterial(color: blue)])
        water.position = [tankX, -0.18 + waterHeight / 2, 0]; root.addChild(water)
        for x in [-0.095, 0.095] as [Float] {
            line(from: [tankX + x, -0.18, 0.09], to: [tankX + x, 0.20, 0.09], thickness: 0.004, color: .lightGray, root: root)
        }
        line(from: [tankX - 0.095, -0.18, 0.09], to: [tankX + 0.095, -0.18, 0.09], thickness: 0.004, color: .lightGray, root: root)
        let initialY: Float = -0.18 + (20.0 / 30) * 0.38
        line(from: [tankX - 0.10, initialY, 0.09], to: [tankX + 0.10, initialY, 0.09], thickness: 0.003, color: gold, root: root)
        label("initial 20 L", at: [tankX, initialY - 0.018, 0.095], size: 0.016, color: gold, to: root)
        label(String(format: "%.2f L", CalculusLesson.amount(at: t)), at: [tankX, 0.25, 0], size: 0.030, color: blue, to: root)
        label("Amount", at: [tankX, -0.24, 0], size: 0.021, color: .white, to: root)
        label("Schematic tank • 0–30 L scale", at: [tankX, -0.30, 0], size: 0.013, color: .lightGray, to: root)
        return root
    }

    static func fillArea(from start: Double, to end: Double, color: UIColor, point: (Double, Double) -> SIMD3<Float>, root: Entity) {
        guard end > start else { return }
        var descriptor = MeshDescriptor(name: "signed-area")
        descriptor.positions = MeshBuffers.Positions([point(start, 0), point(start, CalculusLesson.rate(at: start)), point(end, CalculusLesson.rate(at: end)), point(end, 0)])
        // Include reverse faces so the same signed area remains visible from behind.
        descriptor.primitives = .triangles([0, 1, 2, 0, 2, 3, 2, 1, 0, 3, 2, 0])
        if let mesh = try? MeshResource.generate(from: [descriptor]) {
            let area = ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: color)])
            area.position.z = -0.004; root.addChild(area)
        }
    }

    static func history(selected: String, comparison: String?) -> Entity {
        let root = Entity()
        label("RIGHTS IN MOTION", at: [0, 0.32, 0], size: 0.028, color: gold, to: root)
        label("Selected events • 1954–1968", at: [0, 0.27, 0], size: 0.020, color: .white, to: root)
        func x(_ year: Int) -> Float { -0.46 + Float(year - 1954) / 14 * 0.92 }
        line(from: [x(1954), 0, 0], to: [x(1968), 0, 0], thickness: 0.005, color: .lightGray, root: root)
        for (index, event) in HistoryLesson.events.enumerated() {
            let active = selected == event.id
            let compared = comparison == event.id
            let color = active ? gold : compared ? teal : blue
            let sphere = ModelEntity(mesh: .generateSphere(radius: active ? 0.024 : 0.017), materials: [UnlitMaterial(color: color)])
            sphere.position = [x(event.year), 0, 0]
            sphere.name = "history:" + event.id
            sphere.components.set(InputTargetComponent()); sphere.components.set(HoverEffectComponent()); sphere.generateCollisionShapes(recursive: false)
            root.addChild(sphere)
            let y: Float = index % 2 == 0 ? 0.14 : -0.14
            line(from: [x(event.year), 0, 0], to: [x(event.year), y * 0.8, 0], thickness: 0.002, color: color, root: root)
            label(String(event.year), at: [x(event.year), y, 0.015], size: 0.021, color: color, to: root)
            let shortTitles = ["Brown", "Montgomery", "Freedom Rides", "Civil Rights Act", "Voting Rights Act", "Fair Housing Act"]
            label(shortTitles[index], at: [x(event.year), y + (y > 0 ? 0.03 : -0.03), 0.015], size: 0.015, color: .white, to: root)
            if let end = event.endYear {
                line(from: [x(event.year), -0.04, 0], to: [x(end), -0.04, 0], thickness: 0.010, color: color, root: root)
                label("1955–56", at: [(x(event.year) + x(end)) / 2, -0.07, 0], size: 0.015, color: .lightGray, to: root)
            }
        }
        label("Position shows time, not direct causation.", at: [0, -0.28, 0.02], size: 0.020, color: .white, to: root)
        label("Select a year. Compare action, change, and limits at your study desk.", at: [0, -0.33, 0.02], size: 0.016, color: .lightGray, to: root)
        return root
    }

    static func line(from a: SIMD3<Float>, to b: SIMD3<Float>, thickness: Float, color: UIColor, root: Entity) {
        let delta = b - a
        let distance = simd_length(delta)
        guard distance > 0.00001 else { return }
        let rod = ModelEntity(mesh: .generateCylinder(height: distance, radius: thickness / 2), materials: [UnlitMaterial(color: color)])
        rod.position = (a + b) / 2
        rod.orientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: delta / distance)
        root.addChild(rod)
    }
    static func ring(center: SIMD3<Float>, radius: Float, color: UIColor, to root: Entity) {
        for i in 0..<48 {
            let a = Float(i) / 48 * 2 * .pi
            let b = Float(i + 1) / 48 * 2 * .pi
            line(from: center + [cos(a) * radius, sin(a) * radius, -0.025], to: center + [cos(b) * radius, sin(b) * radius, -0.025], thickness: 0.004, color: color, root: root)
        }
    }
    static func label(_ text: String, at position: SIMD3<Float>, size: Float, color: UIColor, to root: Entity) {
        let mesh = MeshResource.generateText(text, extrusionDepth: 0.0004, font: .systemFont(ofSize: CGFloat(size), weight: .medium))
        let entity = ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: color)])
        let bounds = entity.visualBounds(relativeTo: nil)
        entity.position = position - [bounds.center.x, bounds.center.y, 0]
        root.addChild(entity)
    }
}
