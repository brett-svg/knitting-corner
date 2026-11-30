import Foundation

/// The values on the new/edit project form.
struct ProjectDraft: Equatable {
    var name = ""
    var status = ProjectStatus.planned
    var patternID: String?
    var recipient = ""
    var hasGiftDate = false
    var giftDate = Date.now
    var notes = ""

    init() {}

    init(_ project: ProjectDTO) {
        name = project.name
        status = project.status
        patternID = project.patternId
        recipient = project.recipient ?? ""
        if let gift = project.gift {
            hasGiftDate = true
            giftDate = gift
        }
        notes = project.notes ?? ""
    }

    /// Starting from a pattern: named after it and linked to it.
    init(pattern: PatternDTO) {
        name = pattern.name
        patternID = pattern.id
    }

    private static func trimmed(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    private var giftDay: String? { hasGiftDate ? DayFormat.string(from: giftDate) : nil }

    /// What's missing before it can be saved, or nil.
    var problem: String? {
        Self.trimmed(name) == nil ? String(localized: "Give the project a name.") : nil
    }

    var newProject: NewProject {
        NewProject(name: Self.trimmed(name) ?? "", status: status, patternId: patternID,
                   recipient: Self.trimmed(recipient), giftDate: giftDay, notes: Self.trimmed(notes),
                   finishedOn: status == .completed ? DayFormat.string(from: .now) : nil)
    }

    /// Only what changed since `original`.
    func patch(from original: ProjectDraft) -> FieldPatch {
        var patch = FieldPatch()
        func text(_ key: String, _ old: String?, _ new: String?) {
            if old != new { patch.set(key, new.map(FieldPatch.Value.text) ?? .null) }
        }
        text("name", Self.trimmed(original.name), Self.trimmed(name))
        text("recipient", Self.trimmed(original.recipient), Self.trimmed(recipient))
        text("notes", Self.trimmed(original.notes), Self.trimmed(notes))
        text("giftDate", original.giftDay, giftDay)
        text("patternId", original.patternID, patternID)
        if status != original.status {
            patch.set("status", .text(status.rawValue))
            if status == .completed {
                patch.set("progress", .decimal(1))
                patch.set("finishedOn", .text(DayFormat.string(from: .now)))
            }
        }
        return patch
    }
}
