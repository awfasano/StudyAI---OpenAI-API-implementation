import SwiftUI
import RealityKit
import StudySpatialCore
import UIKit

struct AnatomyVolumeView: View {
    @Environment(AnatomyState.self) private var model

    var body: some View {
        AnatomySceneView(isVolume: true)
            .onAppear { model.volumeIsOpen = true }
            .onDisappear { model.volumeIsOpen = false }
    }
}

/// A deliberately schematic, locally authored organ atlas. Geometry is never inferred from user notes.
struct AnatomySceneView: View {
    @Environment(AnatomyState.self) private var model
    let isVolume: Bool

    var body: some View {
        GeometryReader3D { geometry in
            RealityView { content, attachments in
                let root = Entity()
                root.name = "anatomy-scene"
                content.add(root)
                if isVolume, let controls = attachments.entity(for: "anatomy-controls") {
                    content.add(controls)
                }
            } update: { content, attachments in
                guard let root = content.entities.first(where: { $0.name.hasPrefix("anatomy-scene") }) else { return }
                let signature = "anatomy-scene:" + model.sceneSignature
                if root.name != signature {
                    root.children.removeAll()
                    root.addChild(AnatomyGeometry.backdrop())
                    let atlas = AnatomyGeometry.make(model: model)
                    atlas.name = "anatomy-atlas"
                    root.addChild(atlas)
                    root.name = signature
                }
                let bounds = content.convert(geometry.frame(in: .local), from: .local, to: .scene)
                let factor = min(bounds.extents.x / 1.04, bounds.extents.y / (isVolume ? 1.02 : 0.88)) * (isVolume ? 0.86 : 0.78)
                root.scale = SIMD3(repeating: max(0.01, factor))
                // Scene bounds can gain a depth offset when a volume opens. Their extents,
                // not their center, are the stable coordinate system for these root entities.
                root.position = isVolume ? SIMD3(0, 0.055, 0) : .zero
                let orientation = simd_quatf(angle: Float(model.rotation) * .pi / 180, axis: [0, 1, 0])
                root.children.first(where: { $0.name == "anatomy-atlas" })?.orientation = orientation
                // Callouts remain readable as the anatomy turns; their endpoints track
                // the rotated organs. Turning does not change anatomical left and right.
                let labelSignature = "anatomy-labels:\(model.sceneSignature):\(model.rotation)"
                if root.children.first(where: { $0.name.hasPrefix("anatomy-labels:") })?.name != labelSignature {
                    root.children.filter { $0.name.hasPrefix("anatomy-labels:") }.forEach { $0.removeFromParent() }
                    let labels = AnatomyGeometry.labels(model: model, orientation: orientation)
                    labels.name = labelSignature
                    root.addChild(labels)
                }
                if isVolume, let controls = attachments.entity(for: "anatomy-controls") {
                    if !content.entities.contains(where: { $0 === controls }) { content.add(controls) }
                    controls.position = SIMD3(0, -bounds.extents.y * 0.32, bounds.extents.z * 0.2)
                }
            } attachments: {
                Attachment(id: "anatomy-controls") {
                    AnatomyVolumeControls().environment(model)
                }
            }
            .gesture(SpatialTapGesture().targetedToAnyEntity().onEnded { value in
                var hit: Entity? = value.entity
                while let entity = hit {
                    if entity.name.hasPrefix("anatomy:"),
                       let part = AnatomyPart(rawValue: String(entity.name.dropFirst("anatomy:".count))) {
                        model.select(part)
                        break
                    }
                    hit = entity.parent
                }
            })
            .accessibilityLabel("Schematic anatomy model, \(model.selectedPart.name) selected")
        }
    }
}

private struct AnatomyVolumeControls: View {
    @Environment(AnatomyState.self) private var model

    var body: some View {
        VStack(spacing: 8) {
            Text(model.selectedPart.name).font(.headline)
            HStack(spacing: 12) {
                Button { step(-1) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Previous organ in this system")
                Button { step(1) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel("Next organ in this system")
                Divider().frame(height: 22)
                Button { model.rotate(by: -20) } label: { Image(systemName: "rotate.left") }
                    .accessibilityLabel("Rotate anatomy left")
                Button { model.rotate(by: 20) } label: { Image(systemName: "rotate.right") }
                    .accessibilityLabel("Rotate anatomy right")
                Button(model.isolateSelection ? "Show system" : "Isolate") { model.isolateSelection.toggle() }
                    .tint(model.isolateSelection ? .mint : .white)
                Button { model.showLabels.toggle() } label: { Image(systemName: model.showLabels ? "tag.fill" : "tag") }
                    .accessibilityLabel(model.showLabels ? "Hide organ labels" : "Show organ labels")
                Button("Reset view") { model.resetView() }
            }.buttonStyle(.bordered)
            Text("Schematic, not to scale · some connecting pathways are omitted")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .glassBackgroundEffect()
    }

    private func step(_ direction: Int) {
        let parts = AnatomyPart.allCases.filter { model.system == .all || $0.system == model.system }
        guard !parts.isEmpty else { return }
        let index = parts.firstIndex(of: model.selectedPart) ?? 0
        model.select(parts[(index + direction + parts.count) % parts.count])
    }
}

@MainActor
private enum AnatomyGeometry {
    // Reuse mesh resources across the many rounded tube segments and organ lobes.
    static let sphereMesh = MeshResource.generateSphere(radius: 1)
    static let cylinderMesh = MeshResource.generateCylinder(height: 1, radius: 1)
    static let paper = UIColor(red: 0.91, green: 0.97, blue: 1, alpha: 1)
    static let outline = UIColor(red: 0.22, green: 0.40, blue: 0.49, alpha: 1)
    static let mint = UIColor(red: 0.38, green: 0.95, blue: 0.78, alpha: 1)
    static let gold = UIColor(red: 1, green: 0.82, blue: 0.37, alpha: 1)

    static func backdrop() -> Entity {
        let root = Entity()
        let plate = ModelEntity(mesh: .generateBox(size: [1.0, 0.84, 0.012], cornerRadius: 0.045), materials: [UnlitMaterial(color: UIColor(red: 0.025, green: 0.064, blue: 0.092, alpha: 1))])
        plate.position = [0, 0, -0.215]
        root.addChild(plate)
        text("EXPLORE YOUR ANATOMY", at: [0, 0.385, -0.19], size: 0.019, color: mint, to: root)
        return root
    }

    static func make(model: AnatomyState) -> Entity {
        let root = Entity()
        silhouette(to: root)
        for part in model.visibleParts {
            let organ = makeOrgan(part)
            organ.name = "anatomy:" + part.rawValue
            markSelectable(organ, part: part)
            root.addChild(organ)
            if part == model.selectedPart { selection(for: part, to: root) }
        }
        return root
    }

    static func labels(model: AnatomyState, orientation: simd_quatf) -> Entity {
        let root = Entity()
        if model.showLabels {
            for part in model.visibleParts {
                callout(for: part, selected: part == model.selectedPart, orientation: orientation, to: root)
            }
        }
        let degrees = (model.rotation.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        if degrees < 45 || degrees > 315 {
            text("PERSON'S RIGHT", at: [-0.315, -0.365, 0.13], size: 0.014, color: paper, to: root)
            text("PERSON'S LEFT", at: [0.315, -0.365, 0.13], size: 0.014, color: paper, to: root)
            text("front view", at: [0, -0.365, 0.13], size: 0.013, color: mint, to: root)
        } else if degrees > 135 && degrees < 225 {
            text("PERSON'S LEFT", at: [-0.315, -0.365, 0.13], size: 0.014, color: paper, to: root)
            text("PERSON'S RIGHT", at: [0.315, -0.365, 0.13], size: 0.014, color: paper, to: root)
            text("back view", at: [0, -0.365, 0.13], size: 0.013, color: mint, to: root)
        } else {
            text("SIDE VIEW · left and right belong to the person", at: [0, -0.365, 0.13], size: 0.014, color: paper, to: root)
        }
        return root
    }

    static func silhouette(to root: Entity) {
        // The open outline gives body context without putting an opaque torso in front of organs.
        let contour: [SIMD3<Float>] = [
            [-0.027, 0.225, -0.11], [-0.049, 0.236, -0.105], [-0.066, 0.274, -0.105],
            [-0.063, 0.315, -0.105], [-0.039, 0.345, -0.105], [0, 0.354, -0.105],
            [0.039, 0.345, -0.105], [0.063, 0.315, -0.105], [0.066, 0.274, -0.105],
            [0.049, 0.236, -0.105], [0.027, 0.225, -0.11], [0.027, 0.204, -0.105],
            [0.084, 0.188, -0.105], [0.132, 0.165, -0.105], [0.158, 0.104, -0.105],
            [0.164, 0.014, -0.105], [0.151, -0.085, -0.105], [0.137, -0.141, -0.105],
            [0.127, -0.2, -0.105], [0.112, -0.267, -0.105], [0.071, -0.314, -0.105],
            [0, -0.329, -0.105], [-0.071, -0.314, -0.105], [-0.112, -0.267, -0.105],
            [-0.127, -0.2, -0.105], [-0.137, -0.141, -0.105], [-0.151, -0.085, -0.105],
            [-0.164, 0.014, -0.105], [-0.158, 0.104, -0.105], [-0.132, 0.165, -0.105],
            [-0.084, 0.188, -0.105], [-0.027, 0.204, -0.105], [-0.027, 0.225, -0.11]
        ]
        tube(contour, radius: 0.003, color: outline, to: root)
        // A second depth contour communicates that organs occupy a volume.
        tube([[-0.115, 0.15, -0.10], [-0.14, 0.10, -0.15], [-0.13, -0.10, -0.16], [-0.09, -0.26, -0.12]], radius: 0.0018, color: outline, to: root)
        tube([[0.115, 0.15, -0.10], [0.14, 0.10, -0.15], [0.13, -0.10, -0.16], [0.09, -0.26, -0.12]], radius: 0.0018, color: outline, to: root)
    }

    static func makeOrgan(_ part: AnatomyPart) -> Entity {
        let root = Entity()
        let color = tint(part)
        switch part {
        case .brain:
            for side: Float in [-1, 1] {
                ellipsoid(at: [side * 0.025, 0.292, 0.0], size: [0.035, 0.048, 0.039], color: color, to: root)
                ellipsoid(at: [side * 0.022, 0.263, -0.025], size: [0.026, 0.020, 0.024], color: color, to: root)
                for row in 0..<4 {
                    let y: Float = 0.27 + Float(row) * 0.014
                    tube([[side * 0.008, y, 0.034], [side * 0.023, y + 0.005, 0.041], [side * 0.039, y, 0.034]], radius: 0.0017, color: UIColor(red: 0.67, green: 0.48, blue: 0.91, alpha: 1), to: root)
                }
            }
        case .trachea:
            tube([[0, 0.218, 0.015], [0, 0.139, 0.015]], radius: 0.009, color: color, to: root)
            for index in 0..<7 {
                let y = 0.146 + Float(index) * 0.010
                tube([[-0.008, y, 0.022], [0, y - 0.001, 0.026], [0.008, y, 0.022]], radius: 0.0015, color: paper, to: root)
            }
            tube([[0, 0.14, 0.015], [-0.022, 0.117, 0.025], [-0.049, 0.106, 0.031]], radius: 0.006, color: color, to: root)
            tube([[0, 0.14, 0.015], [0.021, 0.116, 0.025], [0.047, 0.105, 0.031]], radius: 0.006, color: color, to: root)
        case .leftLung, .rightLung:
            let left = part == .leftLung
            let side: Float = left ? 1 : -1
            let x: Float = side * 0.071
            ellipsoid(at: [x, 0.100, -0.005], size: [left ? 0.037 : 0.043, 0.073, 0.038], color: color, to: root)
            ellipsoid(at: [x + side * 0.006, 0.052, -0.006], size: [left ? 0.038 : 0.044, 0.040, 0.041], color: color, to: root)
            // Fissure cues, not a clinically precise lobe segmentation.
            tube([[x - side * 0.025, 0.095, 0.031], [x, 0.073, 0.034], [x + side * 0.030, 0.057, 0.027]], radius: 0.0019, color: UIColor(red: 0.13, green: 0.57, blue: 0.65, alpha: 1), to: root)
            if !left {
                tube([[x - 0.035, 0.096, 0.024], [x, 0.098, 0.034], [x + 0.022, 0.098, 0.029]], radius: 0.0018, color: UIColor(red: 0.13, green: 0.57, blue: 0.65, alpha: 1), to: root)
            }
        case .heart:
            let body = ellipsoid(at: [0.020, 0.065, 0.068], size: [0.029, 0.039, 0.028], color: color, to: root)
            body.orientation = simd_quatf(angle: 0.37, axis: [0, 0, 1])
            ellipsoid(at: [0.044, 0.041, 0.066], size: [0.018, 0.025, 0.023], color: color, to: root)
            tube([[0.011, 0.092, 0.067], [0.009, 0.115, 0.059], [0.025, 0.125, 0.048], [0.041, 0.116, 0.034]], radius: 0.0065, color: UIColor(red: 1, green: 0.48, blue: 0.49, alpha: 1), to: root)
            tube([[0.018, 0.096, 0.088], [-0.002, 0.112, 0.077], [-0.020, 0.104, 0.058]], radius: 0.005, color: UIColor(red: 0.39, green: 0.68, blue: 1, alpha: 1), to: root)
            tube([[0.005, 0.080, 0.094], [0.021, 0.070, 0.096], [0.035, 0.048, 0.087]], radius: 0.0016, color: UIColor(red: 1, green: 0.74, blue: 0.66, alpha: 1), to: root)
        case .liver:
            let major = ellipsoid(at: [-0.060, -0.024, 0.042], size: [0.064, 0.034, 0.039], color: color, to: root)
            major.orientation = simd_quatf(angle: -0.19, axis: [0, 0, 1])
            let minor = ellipsoid(at: [-0.008, -0.015, 0.040], size: [0.049, 0.021, 0.025], color: color, to: root)
            minor.orientation = simd_quatf(angle: 0.12, axis: [0, 0, 1])
            tube([[-0.03, 0.002, 0.069], [-0.025, -0.017, 0.078], [-0.025, -0.035, 0.068]], radius: 0.0018, color: UIColor(red: 0.71, green: 0.36, blue: 0.15, alpha: 1), to: root)
        case .stomach:
            tube([[0.037, 0.001, 0.012], [0.051, -0.023, 0.019], [0.071, -0.045, 0.043]], radius: 0.008, color: color, to: root)
            let body = ellipsoid(at: [0.076, -0.065, 0.046], size: [0.031, 0.037, 0.028], color: color, to: root)
            body.orientation = simd_quatf(angle: -0.25, axis: [0, 0, 1])
            tube([[0.078, -0.084, 0.046], [0.067, -0.098, 0.045], [0.045, -0.098, 0.044], [0.031, -0.086, 0.044]], radius: 0.012, color: color, to: root)
            tube([[0.077, -0.043, 0.072], [0.085, -0.063, 0.075], [0.077, -0.081, 0.069]], radius: 0.0015, color: UIColor(red: 1, green: 0.86, blue: 0.57, alpha: 1), to: root)
        case .smallIntestine:
            // A schematic continuous coiled tube; individual bowel loops are not a patient model.
            var points: [SIMD3<Float>] = []
            for row in 0..<5 {
                let y = -0.119 - Float(row) * 0.021
                for step in 0...14 {
                    let phase = Float(step) / 14
                    let direction: Float = row % 2 == 0 ? 1 : -1
                    let x = direction * (-0.054 + phase * 0.108)
                    points.append([x, y + sin(phase * .pi) * 0.005, 0.045 + sin(phase * .pi * 2) * 0.010])
                }
            }
            tube(points, radius: 0.007, color: color, to: root)
        case .largeIntestine:
            let points: [SIMD3<Float>] = [[-0.082, -0.214, 0.024], [-0.092, -0.187, 0.024], [-0.094, -0.142, 0.025], [-0.087, -0.106, 0.027], [-0.065, -0.093, 0.030], [-0.020, -0.101, 0.031], [0.027, -0.097, 0.031], [0.069, -0.090, 0.030], [0.091, -0.106, 0.027], [0.094, -0.155, 0.023], [0.085, -0.196, 0.023], [0.062, -0.221, 0.024], [0.029, -0.232, 0.015], [0.010, -0.222, -0.005], [0, -0.232, -0.026], [0, -0.260, -0.039]]
            tube(points, radius: 0.011, color: color, to: root)
            // Segment accents help separate this outer frame from the smaller internal coils.
            for index in [1, 2, 4, 6, 8, 9, 11] {
                ellipsoid(at: points[index], size: [0.012, 0.013, 0.012], color: UIColor(red: 1, green: 0.64, blue: 0.44, alpha: 1), to: root)
            }
        case .leftKidney, .rightKidney:
            let left = part == .leftKidney
            let side: Float = left ? 1 : -1
            let x: Float = side * 0.075
            let y: Float = left ? -0.057 : -0.069
            var arc: [SIMD3<Float>] = []
            for step in 0...14 {
                let angle = (Float(step) / 14 * 240 + 60) * .pi / 180
                // The concave edge faces medially, toward the body's midline.
                arc.append([x - side * cos(angle) * 0.012, y + sin(angle) * 0.023, -0.071])
            }
            tube(arc, radius: 0.012, color: color, to: root)
            tube([[x - side * 0.006, y - 0.009, -0.066], [side * 0.052, -0.135, -0.063], [side * 0.029, -0.218, -0.030], [side * 0.012, -0.263, 0.012]], radius: 0.0026, color: UIColor(red: 0.82, green: 0.72, blue: 1, alpha: 1), to: root)
        case .bladder:
            ellipsoid(at: [0, -0.272, 0.026], size: [0.029, 0.025, 0.026], color: color, to: root)
            tube([[0, -0.291, 0.026], [0, -0.313, 0.022]], radius: 0.004, color: color, to: root)
            tube([[-0.014, -0.264, 0.048], [0, -0.273, 0.052], [0.014, -0.264, 0.048]], radius: 0.0016, color: UIColor(red: 0.89, green: 0.77, blue: 1, alpha: 1), to: root)
        }
        return root
    }

    static func tint(_ part: AnatomyPart) -> UIColor {
        switch part {
        case .brain: UIColor(red: 0.79, green: 0.65, blue: 1, alpha: 1)
        case .trachea: UIColor(red: 0.55, green: 0.93, blue: 0.94, alpha: 1)
        case .leftLung, .rightLung: UIColor(red: 0.28, green: 0.80, blue: 0.84, alpha: 1)
        case .heart: UIColor(red: 1, green: 0.35, blue: 0.43, alpha: 1)
        case .liver: UIColor(red: 0.90, green: 0.53, blue: 0.25, alpha: 1)
        case .stomach: UIColor(red: 1, green: 0.72, blue: 0.33, alpha: 1)
        case .smallIntestine: UIColor(red: 1, green: 0.73, blue: 0.54, alpha: 1)
        case .largeIntestine: UIColor(red: 0.92, green: 0.45, blue: 0.35, alpha: 1)
        case .leftKidney, .rightKidney: UIColor(red: 0.81, green: 0.39, blue: 0.65, alpha: 1)
        case .bladder: UIColor(red: 0.67, green: 0.53, blue: 0.94, alpha: 1)
        }
    }

    static func center(_ part: AnatomyPart) -> SIMD3<Float> {
        switch part {
        case .brain: [0, 0.292, 0.045]
        case .trachea: [0, 0.189, 0.035]
        case .rightLung: [-0.080, 0.101, 0.040]
        case .leftLung: [0.080, 0.101, 0.040]
        case .heart: [0.030, 0.065, 0.106]
        case .liver: [-0.067, -0.025, 0.088]
        case .stomach: [0.081, -0.067, 0.082]
        case .smallIntestine: [0.025, -0.160, 0.067]
        case .largeIntestine: [-0.091, -0.155, 0.049]
        case .leftKidney: [0.088, -0.057, -0.040]
        case .rightKidney: [-0.088, -0.069, -0.040]
        case .bladder: [0, -0.274, 0.058]
        }
    }

    static func callout(_ part: AnatomyPart) -> SIMD3<Float> {
        switch part {
        case .brain: [-0.32, 0.295, 0.13]
        case .trachea: [0.32, 0.235, 0.13]
        case .rightLung: [-0.32, 0.15, 0.13]
        case .leftLung: [0.32, 0.15, 0.13]
        case .heart: [0.32, 0.060, 0.13]
        case .liver: [-0.32, -0.005, 0.13]
        case .stomach: [0.32, -0.037, 0.13]
        case .smallIntestine: [0.32, -0.180, 0.13]
        case .largeIntestine: [-0.32, -0.180, 0.13]
        case .leftKidney: [0.32, -0.110, 0.13]
        case .rightKidney: [-0.32, -0.095, 0.13]
        case .bladder: [-0.32, -0.280, 0.13]
        }
    }

    static func callout(for part: AnatomyPart, selected: Bool, orientation: simd_quatf, to root: Entity) {
        let anchor = orientation.act(center(part))
        var labelPosition = callout(part)
        if orientation.act(SIMD3<Float>(1, 0, 0)).x < 0 {
            labelPosition.x *= -1
        }
        let side: Float = labelPosition.x > 0 ? 1 : -1
        let color = selected ? gold : tint(part)
        tube([anchor, [side * 0.175, labelPosition.y - 0.018, 0.13], [labelPosition.x + side * 0.10, labelPosition.y - 0.018, 0.13]], radius: selected ? 0.0015 : 0.0008, color: color, to: root)
        ellipsoid(at: anchor, size: [0.003, 0.003, 0.003], color: color, to: root)
        text(part.name, at: labelPosition, size: selected ? 0.020 : 0.017, color: color, to: root)
        if part == .leftKidney || part == .rightKidney {
            text("toward the back", at: labelPosition + [0, -0.036, 0], size: 0.011, color: paper, to: root)
        }
    }

    static func selection(for part: AnatomyPart, to root: Entity) {
        let center = part == .largeIntestine ? SIMD3<Float>(0, -0.16, 0.07) : self.center(part)
        let radius: Float
        switch part {
        case .brain: radius = 0.064
        case .leftLung, .rightLung: radius = 0.067
        case .liver: radius = 0.062
        case .smallIntestine: radius = 0.066
        case .largeIntestine: radius = 0.112
        case .trachea: radius = 0.034
        default: radius = 0.042
        }
        // Broken corner arcs identify the selection without hiding its shape behind a highlight mesh.
        for quadrant in 0..<4 {
            var points: [SIMD3<Float>] = []
            for step in 0...9 {
                let angle = (Float(quadrant) * 90 + 20 + Float(step) / 9 * 30) * .pi / 180
                points.append([center.x + cos(angle) * radius, center.y + sin(angle) * radius, max(center.z + 0.015, 0.12)])
            }
            tube(points, radius: 0.0018, color: gold, to: root)
        }
    }

    static func markSelectable(_ entity: Entity, part: AnatomyPart) {
        entity.name = "anatomy:" + part.rawValue
        if let model = entity as? ModelEntity {
            model.components.set(InputTargetComponent())
            model.components.set(HoverEffectComponent())
            model.generateCollisionShapes(recursive: false)
        }
        for child in entity.children { markSelectable(child, part: part) }
    }

    @discardableResult
    static func ellipsoid(at position: SIMD3<Float>, size: SIMD3<Float>, color: UIColor, to root: Entity) -> ModelEntity {
        let entity = ModelEntity(mesh: sphereMesh, materials: [UnlitMaterial(color: color)])
        entity.scale = size
        entity.position = position
        root.addChild(entity)
        return entity
    }

    static func tube(_ points: [SIMD3<Float>], radius: Float, color: UIColor, to root: Entity) {
        guard points.count > 1 else { return }
        for index in 0..<(points.count - 1) {
            let a = points[index], b = points[index + 1], delta = b - a
            let length = simd_length(delta)
            guard length > 0.00001 else { continue }
            let segment = ModelEntity(mesh: cylinderMesh, materials: [UnlitMaterial(color: color)])
            segment.scale = [radius, length, radius]
            segment.position = (a + b) / 2
            segment.orientation = simd_quatf(from: [0, 1, 0], to: delta / length)
            root.addChild(segment)
        }
        for point in points {
            ellipsoid(at: point, size: SIMD3(repeating: radius), color: color, to: root)
        }
    }

    static func text(_ value: String, at position: SIMD3<Float>, size: Float, color: UIColor, to root: Entity) {
        let mesh = MeshResource.generateText(value, extrusionDepth: 0.0003, font: .systemFont(ofSize: CGFloat(size), weight: .medium))
        let entity = ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: color)])
        let bounds = entity.visualBounds(relativeTo: nil)
        entity.position = position - [bounds.center.x, bounds.center.y, 0]
        root.addChild(entity)
    }
}
