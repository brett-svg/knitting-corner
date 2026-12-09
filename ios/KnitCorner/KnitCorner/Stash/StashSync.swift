import Foundation
import SwiftData

/// Makes the on-device copy of the stash match what the server returned.
enum StashSync {
    /// Bumped by every change made on the phone (edit, delete). A refresh that started before
    /// a change carries an older list and must not be applied over it (see `StashStore.refresh`).
    private(set) static var localChanges = 0

    /// For changes made through the server that aren't applied on the phone directly (a move).
    static func noteLocalChange() { localChanges += 1 }

    /// Updates existing yarns, inserts new ones, and deletes any the server no longer has.
    static func apply(_ yarns: [YarnDTO], to context: ModelContext) throws {
        let existing = try context.fetch(FetchDescriptor<StashYarn>())
        var byID = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for dto in yarns {
            if let yarn = byID.removeValue(forKey: dto.id) {
                yarn.update(from: dto)
            } else {
                context.insert(StashYarn(dto))
            }
        }
        for gone in byID.values {
            context.delete(gone)
        }
        try context.save()
    }

    /// Stores one yarn as the server now has it, e.g. right after an edit.
    static func upsert(_ dto: YarnDTO, in context: ModelContext) throws {
        let id = dto.id
        let found = try context.fetch(FetchDescriptor<StashYarn>(predicate: #Predicate { $0.id == id }))
        if let yarn = found.first {
            yarn.update(from: dto)
        } else {
            context.insert(StashYarn(dto))
        }
        localChanges += 1
        try context.save()
    }

    /// Drops one yarn from the phone, e.g. right after deleting it on the server.
    static func remove(id: String, from context: ModelContext) throws {
        try context.delete(model: StashYarn.self, where: #Predicate { $0.id == id })
        localChanges += 1
        try context.save()
    }

    /// Removes every cached yarn. Called on sign-out so the next person sees nothing.
    static func wipe(_ context: ModelContext) throws {
        try context.delete(model: StashYarn.self)
        try context.save()
    }
}
