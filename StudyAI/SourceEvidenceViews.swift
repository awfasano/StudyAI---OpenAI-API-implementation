import SwiftUI
import FirebaseAuth

@MainActor struct SourceEvidenceLinks: View {
    let references: [StudySourceReference]
    let studySet: ImportedStudySet
    var archive: SourceEvidenceArchive? = nil
    @State private var selected: SourceEvidenceLocation?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if references.isEmpty {
                Text("No verified source location was provided for this explanation.").font(.caption).foregroundColor(.secondary)
            } else {
                ForEach(references) { reference in
                    if let location = studySet.sourceIndex?.first(where: { $0.id == reference.id }) {
                        Button { selected = location } label: {
                            Label(location.label, systemImage: location.kind == .image ? "photo" : "text.quote")
                                .font(.subheadline.weight(.semibold)).frame(minHeight: 44, alignment: .leading)
                        }.buttonStyle(.plain).accessibilityIdentifier("source.evidence.\(reference.id)")
                    }
                }
            }
        }.sheet(item: $selected) { location in
            SourceEvidenceDetailView(studySet: studySet, location: location, archive: archive)
        }
    }
}

@MainActor private struct SourceEvidenceDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let studySet: ImportedStudySet
    let location: SourceEvidenceLocation
    let archive: SourceEvidenceArchive?
    @State private var sourceItem: SourceEvidenceItem?
    @State private var accountID: String?

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(location.label).font(.title2.bold())
                    Text("The AI selected this source location. Check that it supports the explanation; a link is not a guarantee that the answer is correct.").font(.subheadline).foregroundColor(.secondary)
                    if let item = sourceItem {
                        if let text = item.text {
                            Text(text).font(.body).textSelection(.enabled).padding(20)
                                .frame(maxWidth: .infinity, alignment: .leading).background(Color.white, in: RoundedRectangle(cornerRadius: 18))
                        }
                        if let image = item.image, let picture = UIImage(data: image.jpegData) {
                            Image(uiImage: picture).resizable().scaledToFit().accessibilityLabel("Source picture for this explanation")
                            Text("Prepared source image · \(image.pixelWidth) × \(image.pixelHeight)").font(.caption).foregroundColor(.secondary)
                        }
                    } else {
                        Label("Original source unavailable on this device", systemImage: "doc.questionmark").font(.headline)
                        Text("Source originals are kept only when you choose to retain them on this device. They are never included in cloud history or shared packs. Reopen the original notes to check this location.").font(.body).foregroundColor(.secondary)
                    }
                }.padding(22)
            }.background(AIcademySwiftUIBackground())
                .navigationTitle("Check the source").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.navigationViewStyle(.stack)
            .onAppear {
                accountID = Auth.auth().currentUser?.uid
                let stored = accountID.flatMap { SourceEvidenceVault.shared.load(studySet.id, userID: $0) }
                var mayShowArchive = accountID != nil && archive?.ownerID == accountID
                #if DEBUG
                if archive?.ownerID == "local-source-preview",
                   ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--preview-") }) {
                    mayShowArchive = true
                }
                #endif
                let available = mayShowArchive && archive?.studySetID == studySet.id ? archive : stored
                sourceItem = available?.items.first { $0.id == location.id && $0.location == location }
            }
            .onReceive(NotificationCenter.default.publisher(for: .studyAIAccountDeletionSubmitted)) { notice in
                if notice.userInfo?["userID"] as? String == accountID { sourceItem = nil; dismiss() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .studyAIAccountDeletionAccepted)) { notice in
                if notice.userInfo?["userID"] as? String == accountID { sourceItem = nil; dismiss() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .studyAIUserDidChange)) { _ in
                if Auth.auth().currentUser?.uid != accountID { sourceItem = nil; dismiss() }
            }
    }
}
