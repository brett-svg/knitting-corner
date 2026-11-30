import Foundation

extension LabelDraft {
    /// The form prefilled from a yarn in the stash, for editing it.
    init(_ yarn: StashYarn) {
        self.init()
        func number(_ n: Int) -> String { n > 0 ? String(n) : "" }
        brand = yarn.brand
        productLine = yarn.productLine
        colorway = yarn.colorway
        dyeLot = yarn.dyeLot
        fiber = yarn.fiber
        needleSize = yarn.needleSize
        weight = YarnWeight(rawValue: yarn.weight)
        yardage = number(yarn.yardage)
        meters = number(yarn.meters)
        grams = number(yarn.skeinGrams)
        skeins = yarn.skeins
        locationID = yarn.locationID
        notes = yarn.notes ?? ""
    }

    /// What changed since `original`, compared after trimming, so retyping a value
    /// (or adding a stray space) doesn't count as a change.
    func patch(from original: LabelDraft) -> FieldPatch {
        var patch = FieldPatch()
        let old = original.label, new = label

        func text(_ field: LabelField, _ path: KeyPath<YarnLabel, String?>) {
            if old[keyPath: path] != new[keyPath: path] {
                patch.set(field.serverKey, new[keyPath: path].map(FieldPatch.Value.text) ?? .null)
            }
        }
        func number(_ field: LabelField, _ path: KeyPath<YarnLabel, Int?>) {
            if old[keyPath: path] != new[keyPath: path] {
                patch.set(field.serverKey, new[keyPath: path].map(FieldPatch.Value.number) ?? .null)
            }
        }

        text(.brand, \.brand)
        text(.productLine, \.productLine)
        text(.colorway, \.colorway)
        text(.dyeLot, \.dyeLot)
        text(.fiber, \.fiber)
        text(.weight, \.weightCategory)
        text(.needleSize, \.needleSize)
        number(.yardage, \.yardage)
        number(.meters, \.meters)
        number(.grams, \.skeinWeightGrams)

        if skeins != original.skeins { patch.set("skeins", .number(skeins)) }
        if locationID != original.locationID {
            patch.set("storage_location_id", locationID.map(FieldPatch.Value.text) ?? .null)
        }
        let oldNotes = original.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let newNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if oldNotes != newNotes { patch.set("notes", newNotes.isEmpty ? .null : .text(newNotes)) }
        return patch
    }
}
