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

    func refresh(api: APIClient, context: ModelContext, auth: AuthModel) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let response = try await api.yarns()
            try StashSync.apply(response.yarns, to: context)
            errorMessage = nil
            hasLoadedOnce = true
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }
}
