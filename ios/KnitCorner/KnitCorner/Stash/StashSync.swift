import Foundation
import SwiftData

/// Makes the on-device copy of the stash match what the server returned.
enum StashSync {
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

    /// Removes every cached yarn. Called on sign-out so the next person sees nothing.
    static func wipe(_ context: ModelContext) throws {
        try context.delete(model: StashYarn.self)
        try context.save()
    }
}
