import Foundation
import Observation
import SwiftData

/// Holds an edit to one yarn: the form's values, what they started as, and the save.
@Observable
final class YarnEditor {
    let yarnID: String
    var draft: LabelDraft
    private(set) var isSaving = false
    private(set) var errorMessage: String?
    private let original: LabelDraft

    init(yarn: StashYarn) {
        yarnID = yarn.id
        original = LabelDraft(yarn)
        draft = original
    }

    var hasChanges: Bool { !draft.patch(from: original).isEmpty }

    /// Sends the changes and updates the phone's copy. Returns `true` when the sheet can close.
    func save(auth: AuthModel, context: ModelContext) async -> Bool {
        guard draft.canSave else {
            errorMessage = String(localized: "Add a brand, yarn name or colorway so you can find this yarn again.")
            return false
        }
        let patch = draft.patch(from: original)
        guard !patch.isEmpty else { return true }

        isSaving = true
        defer { isSaving = false }
        do {
            try await auth.api.updateYarn(id: yarnID, patch)
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
            return false
        }
        errorMessage = nil
        // Read back what the server stored (it fills in the bin's name). If that fails the edit
        // still went through, and the next stash refresh picks it up.
        if let fresh = try? await auth.api.yarn(id: yarnID).yarn {
            try? StashSync.upsert(fresh, in: context)
        }
        return true
    }
}
