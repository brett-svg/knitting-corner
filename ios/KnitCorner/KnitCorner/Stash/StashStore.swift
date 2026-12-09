import Foundation
import Observation
import SwiftData

/// Fetches the stash from the server into the on-device copy.
/// Screens read yarn through SwiftData `@Query`, so they show cached yarn instantly
/// and update when a refresh lands.
@Observable
final class StashStore {
    private(set) var isRefreshing = false
    private(set) var errorMessage: String?
    private(set) var hasLoadedOnce = false
    /// Storage bins, for the bin picker when adding yarn.
    private(set) var locations: [StorageLocationDTO] = []

    /// Deletes a yarn on the server, then from the phone. The server also takes it out of any projects.
    func delete(_ id: String, api: APIClient, context: ModelContext) async throws {
        try await api.deleteYarn(id: id)
        try? StashSync.remove(id: id, from: context)
    }

    /// Files many yarns in one bin (nil takes them out of any bin), then reloads.
    func move(_ ids: Set<String>, toBin binID: String?, auth: AuthModel, context: ModelContext) async -> Bool {
        struct Body: Encodable { let ids: [String]; let locationId: String? }
        struct Moved: Decodable { let ok: Bool; let moved: Int }
        do {
            let _: Moved = try await auth.api.send("POST", "api/yarns/move", body: Body(ids: Array(ids), locationId: binID))
            // A refresh already under way has the old bins: make it stand down, wait for it,
            // then load the moved yarn.
            StashSync.noteLocalChange()
            while isRefreshing { try? await Task.sleep(for: .milliseconds(100)) }
            await refresh(api: auth.api, context: context, auth: auth)
            return true
        } catch {
            report(error)
            auth.handle(error)
            return false
        }
    }

    func addBin(named name: String, auth: AuthModel) async throws -> String {
        struct Reply: Decodable { struct Bin: Decodable { let id: String }; let location: Bin }
        struct Body: Encodable { let name: String }
        let reply: Reply = try await auth.api.send("POST", "api/locations", body: Body(name: name))
        return reply.location.id
    }

    /// Shows a failed action (like a delete from the grid) in the stash's error row.
    func report(_ error: Error) {
        errorMessage = error.localizedDescription
    }

    func refresh(api: APIClient, context: ModelContext, auth: AuthModel) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let changesBefore = StashSync.localChanges
        do {
            let response = try await api.yarns()
            // An edit or delete landed while this was loading: this list predates it, so applying
            // it would undo the change (or bring a deleted yarn back). The next refresh catches up.
            if StashSync.localChanges == changesBefore {
                try StashSync.apply(response.yarns, to: context)
            }
            locations = response.locations
            errorMessage = nil
            hasLoadedOnce = true
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }
}
