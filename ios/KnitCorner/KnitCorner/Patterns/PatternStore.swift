import Foundation
import Observation

/// The pattern library, loaded from the server.
@Observable
final class PatternStore {
    private(set) var patterns: [PatternDTO] = []
    private(set) var errorMessage: String?
    private(set) var hasLoaded = false
    /// Showing what was saved on the phone, because the server couldn't be reached.
    private(set) var isOffline = false

    func refresh(auth: AuthModel) async {
        do {
            patterns = try await auth.api.patterns()
            isOffline = auth.api.lastReplyWasSaved
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
        hasLoaded = true
    }

    func pattern(id: String) -> PatternDTO? { patterns.first { $0.id == id } }

    func replace(_ pattern: PatternDTO) {
        if let i = patterns.firstIndex(where: { $0.id == pattern.id }) { patterns[i] = pattern }
    }

    func remove(id: String) { patterns.removeAll { $0.id == id } }

    /// Name, designer, weight and garment type contain every word of `search`.
    static func filter(_ patterns: [PatternDTO], search: String) -> [PatternDTO] {
        let words = search.lowercased().split(separator: " ")
        guard !words.isEmpty else { return patterns }
        return patterns.filter { p in
            let haystack = [p.name, p.designer, p.yarnWeight, p.garmentType]
                .compactMap { $0 }.joined(separator: " ").lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
    }
}
