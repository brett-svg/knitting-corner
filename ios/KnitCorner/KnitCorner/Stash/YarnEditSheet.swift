import SwiftData
import SwiftUI

/// "Edit Yarn": every field from the label, plus skeins, bin and notes.
struct YarnEditSheet: View {
    let locations: [StorageLocationDTO]

    @Environment(AuthModel.self) private var auth
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var editor: YarnEditor
    @State private var isConfirmingDiscard = false

    private let photoPath: String?
    private let swatchHexes: [String]

    init(yarn: StashYarn, locations: [StorageLocationDTO]) {
        self.locations = locations
        photoPath = yarn.imagePath
        swatchHexes = yarn.swatchHexes
        _editor = State(initialValue: YarnEditor(yarn: yarn))
    }

    var body: some View {
        NavigationStack {
            Form {
                if let message = editor.errorMessage {
                    Section { ErrorRow(message: message) }
                }
                PhotoChangeSection(path: photoPath, swatchHexes: swatchHexes) { jpeg in
                    try await auth.api.uploadYarnPhoto(jpeg, yarn: editor.yarnID)
                    // Show the new photo everywhere: refresh this yarn on the phone.
                    if let fresh = try? await auth.api.yarn(id: editor.yarnID).yarn {
                        try? StashSync.upsert(fresh, in: context)
                    }
                }
                YarnFieldSections(draft: $editor.draft, locations: locations)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Edit Yarn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") {
                        if editor.hasChanges { isConfirmingDiscard = true } else { dismiss() }
                    }
                    .confirmationDialog("Discard your changes?", isPresented: $isConfirmingDiscard) {
                        Button("Discard Changes", role: .destructive) { dismiss() }
                        Button("Keep Editing", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if editor.isSaving {
                        ProgressView()
                    } else {
                        Button("Save", systemImage: "checkmark") {
                            Task {
                                if await editor.save(auth: auth, context: context) { dismiss() }
                            }
                        }
                        .accessibilityIdentifier("saveEdits")
                    }
                }
            }
        }
        .tint(Brand.accent)
        // Swiping the sheet away would silently lose edits.
        .interactiveDismissDisabled(editor.hasChanges)
    }
}
