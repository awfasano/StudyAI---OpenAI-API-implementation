import SwiftUI
import StudySpatialCore

struct LessonControls: View {
    @Environment(StudySpaceModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 16) {
            switch model.lesson {
            case .biology: biologyControls
            case .calculus: calculusControls
            case .history: historyControls
            }
            Divider()
            HStack {
                Button { model.rotation = max(-50, model.rotation - 15) } label: { Label("Left", systemImage: "rotate.left") }
                    .disabled(model.rotation <= -50)
                Button { model.rotation = min(50, model.rotation + 15) } label: { Label("Right", systemImage: "rotate.right") }
                    .disabled(model.rotation >= 50)
                Button("Reset") { model.reset() }
            }.font(.footnote)
            Text(model.stateDescription).font(.caption).foregroundStyle(.secondary)
                .accessibilityLabel("Model state. " + model.stateDescription)
            if let selected = model.selectedObject {
                Label(selected, systemImage: "hand.tap").font(.caption).foregroundStyle(.mint)
            }
        }.padding(18).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 24))
    }

    private var biologyControls: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 12) {
            Text("Follow the chromosomes").font(.headline)
            ForEach(MeiosisStage.allCases) { stage in
                Button {
                    model.meiosisStage = stage
                    model.selectedObject = nil
                } label: {
                    HStack {
                        Image(systemName: stage == model.meiosisStage ? "checkmark.circle.fill" : "circle")
                        Text(stage.title).multilineTextAlignment(.leading)
                        Spacer()
                    }
                }.buttonStyle(.borderless).tint(stage == model.meiosisStage ? .mint : .primary)
            }
            Text(model.meiosisStage.explanation).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 18) {
                countTile("Cells", value: "\(model.meiosisStage.cellCount)")
                countTile("Chromosomes / cell", value: "\(model.meiosisStage.chromosomesPerCell)")
                countTile("Chromatids / cell", value: "\(model.meiosisStage.chromatidsPerCell)")
            }
            Toggle("Compare another short-pair orientation", isOn: $model.flipShortPair).font(.footnote)
            Text("Compare two possible meioses, choosing a different orientation before division I. Parent A is teal; parent B is coral. Pair labels and lengths also identify them.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var calculusControls: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 12) {
            Text("Move through time").font(.headline)
            HStack {
                Text("Time")
                Spacer()
                Text(model.time, format: .number.precision(.fractionLength(1))).monospacedDigit()
                Text("min").foregroundStyle(.secondary)
            }
            Slider(value: $model.time, in: 0...3, step: 0.1) { Text("Time in minutes") }.tint(.cyan)
            HStack {
                ForEach(0..<4) { minute in
                    Button("\(minute) min") { model.time = Double(minute) }.buttonStyle(.bordered).font(.caption)
                }
            }
            metric("Net rate", value: CalculusLesson.rate(at: model.time), unit: "L/min")
            metric("Signed change", value: CalculusLesson.netChange(at: model.time), unit: "L")
            metric("Amount in tank", value: CalculusLesson.amount(at: model.time), unit: "L")
            Text("R(t) = 4 − 2t\nA(t) = 20 + 4t − t²")
                .font(.system(.body, design: .rounded).bold()).monospacedDigit()
            Text(model.time > 2 ? "The rate is negative now. The tank is losing water, but it still holds more than the initial 20 L." : "Signed area under the rate graph gives the change. Add the initial 20 L to find the amount.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var historyControls: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 12) {
            Text("A timeline, not a straight path").font(.headline)
            Picker("Explore an event", selection: $model.historyID) {
                ForEach(HistoryLesson.events) { event in
                    Text("\(event.dateRange) · \(event.title)").tag(event.id)
                }
            }.pickerStyle(.menu)
            HistoryEventDetails(event: model.historyEvent)
            Picker("Compare with", selection: $model.comparisonID) {
                Text("No comparison").tag(String?.none)
                ForEach(HistoryLesson.events.filter { $0.id != model.historyID }) { event in
                    Text("\(event.dateRange) · \(event.title)").tag(Optional(event.id))
                }
            }.pickerStyle(.menu)
            if let comparison = model.comparisonEvent, comparison.id != model.historyID {
                Divider()
                Text("\(comparison.dateRange) · \(comparison.title)")
                    .font(.headline).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                HistoryEventDetails(event: comparison)
            }
        }.onChange(of: model.historyID) { _, newValue in
            if model.comparisonID == newValue { model.comparisonID = nil }
        }
    }

    private func countTile(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.title.bold()).foregroundStyle(.mint)
            Text(title).font(.caption2).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func metric(_ title: String, value: Double, unit: String) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Spacer()
            Text(value, format: .number.precision(.fractionLength(2))).monospacedDigit().font(.headline)
            Text(unit).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct HistoryEventDetails: View {
    let event: HistoryEvent
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            detail("Action", event.action)
            detail("Change", event.change)
            detail("Limit", event.limitation)
        }
    }
    private func detail(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased()).font(.caption2.bold()).tracking(1).foregroundStyle(.orange)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
    }
}
