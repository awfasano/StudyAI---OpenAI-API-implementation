import SwiftUI

struct TestPrepSetupView: View {
    @Binding var preferences: TestPrepPreferences
    let questionCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Make the time you have count", systemImage: "clock.fill").font(.headline)
            DatePicker("My test is", selection: $preferences.testDate, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                .accessibilityIdentifier("prep.testDate")
            Stepper("I can study for \(preferences.availableMinutes) minutes", value: $preferences.availableMinutes, in: 15...180, step: 15)
                .accessibilityIdentifier("prep.studyMinutes")
            Text("Combine your materials into one focused guide, a quiz, and a realistic sequence of review blocks. The plan uses the time you choose; it cannot predict your test.")
                .font(.caption).foregroundColor(.secondary)
            if let error = planError {
                Text(error).font(.caption).foregroundColor(.red).accessibilityIdentifier("prep.timeError")
            }
        }.padding(18).background(Color(uiColor: AIcademyTheme.cyan).opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
    }

    private var planError: String? {
        do { _ = try TestPrepPlan.build(preferences, questionCount: questionCount); return nil }
        catch { return error.localizedDescription }
    }
}

struct TestPrepPlanView: View {
    let plan: TestPrepPlan
    let studySetID: UUID
    @ObservedObject private var progress = StudyProgressStore.shared
    @State private var completed: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Your \(plan.availableMinutes)-minute plan", systemImage: "calendar.badge.clock").font(.title2.bold())
            Text("Test: \(plan.testDate.formatted(date: .abbreviated, time: .shortened))").font(.subheadline).foregroundColor(.secondary)
            if plan.timeWasReduced {
                Text("This plan was shortened to fit the time remaining before your test.").font(.caption).foregroundColor(.secondary)
            }
            ForEach(plan.blocks) { block in
                HStack(alignment: .top, spacing: 12) {
                    Button {
                        if completed.contains(block.id) { completed.remove(block.id) } else { completed.insert(block.id) }
                        _ = progress.saveCheckpoint(completed, id: "prep-\(studySetID.uuidString)")
                    } label: {
                        Image(systemName: completed.contains(block.id) ? "checkmark.circle.fill" : "circle").font(.title2).frame(width: 44, height: 44)
                    }.buttonStyle(.plain).accessibilityLabel("\(completed.contains(block.id) ? "Unmark" : "Complete") \(block.title)")
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(block.title) · \(block.minutes) min").font(.headline)
                        Text(block.instructions).font(.subheadline).foregroundColor(.secondary)
                    }.padding(.top, 6)
                }
            }
            Text("The time blocks are estimates. Your checked steps are saved so you can return to this plan. Use quiz results to choose what to revisit next.").font(.caption).foregroundColor(.secondary)
            if let error = progress.errorMessage { Text(error).font(.caption).foregroundColor(.red) }
        }.padding(20).background(Color.white, in: RoundedRectangle(cornerRadius: 24)).accessibilityIdentifier("prep.plan")
            .onAppear { loadProgress() }
            .onChange(of: progress.checkpointRevision) { _ in loadProgress() }
            .onChange(of: progress.accountRevision) { _ in completed = [] }
    }

    private func loadProgress() {
        let saved = progress.checkpoint(id: "prep-\(studySetID.uuidString)", as: Set<String>.self) ?? []
        completed = saved.intersection(Set(plan.blocks.map(\.id)))
    }
}
