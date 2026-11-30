import Foundation
import Observation

/// Needles, hooks, notions and storage bins, loaded from the server.
@Observable
final class ToolStore {
    private(set) var needles: [NeedleDTO] = []
    private(set) var hooks: [HookDTO] = []
    private(set) var notions: [NotionDTO] = []
    private(set) var bins: [BinDTO] = []
    private(set) var errorMessage: String?
    private(set) var hasLoaded = false

    func refresh(auth: AuthModel) async {
        do {
            async let tools = auth.api.tools()
            async let bins = auth.api.bins()
            let (t, b) = try await (tools, bins)
            needles = t.needles.sorted { ($0.sizeMm ?? 0) < ($1.sizeMm ?? 0) }
            hooks = t.hooks.sorted { ($0.sizeMm ?? 0) < ($1.sizeMm ?? 0) }
            notions = t.notions.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            self.bins = b
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
        hasLoaded = true
    }

    /// Runs a change, then reloads. Returns the error message, if any, for the screen to show.
    func perform(auth: AuthModel, _ work: () async throws -> Void) async -> String? {
        var failure: String?
        do {
            try await work()
        } catch {
            failure = error.localizedDescription
            auth.handle(error)
        }
        await refresh(auth: auth)
        return failure
    }
}
