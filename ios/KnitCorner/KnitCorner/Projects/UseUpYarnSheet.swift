import SwiftUI

/// After finishing a project: how many skeins of each yarn did it use? Those come out of the
/// stash; yarn used up completely is removed.
struct UseUpYarnSheet: View {
    let projectID: String
    let yarns: [YarnDTO]
    let onDone: () -> Void

    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var used: [String: Int]
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(projectID: String, yarns: [YarnDTO], onDone: @escaping () -> Void) {
        self.projectID = projectID
        self.yarns = yarns
        self.onDone = onDone
        // Start at 0: the stash may hold more of a yarn than this project used, and taking too
        // many would delete yarn that's still on the shelf (or on another project).
        _used = State(initialValue: Dictionary(uniqueKeysWithValues: yarns.map { ($0.id, 0) }))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("How many skeins did this project use? They come out of your stash. Yarn you use up completely is removed; leftovers stay. You can do this once per project.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let errorMessage { Section { ErrorRow(message: errorMessage) } }
                Section {
                    ForEach(yarns) { yarn in
                        Stepper(value: binding(for: yarn), in: 0...yarn.skeins) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(yarn.name.headline).font(.body.weight(.medium))
                                Text("Used \(used[yarn.id] ?? 0) of \(Plural.skeins(yarn.skeins))")
                                    .font(.footnote)
                                    .foregroundStyle(Color.primary.opacity(0.75))
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } header: {
                    SectionHeader("Skeins Used")
                }
            }
            .navigationTitle("Finished!")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not Now") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Update Stash") { Task { await save() } }
                            .accessibilityIdentifier("useUpYarn")
                    }
                }
            }
        }
        .tint(Brand.accent)
    }

    private func binding(for yarn: YarnDTO) -> Binding<Int> {
        Binding { used[yarn.id] ?? 0 } set: { used[yarn.id] = $0 }
    }

    private func save() async {
        let items = used.filter { $0.value > 0 }.map { (yarnID: $0.key, skeins: $0.value) }
        guard !items.isEmpty else {
            errorMessage = String(localized: "Set how many skeins you used with the + buttons, or tap Not Now.")
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try await auth.api.useYarn(items, forProject: projectID)
            onDone()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }
}
