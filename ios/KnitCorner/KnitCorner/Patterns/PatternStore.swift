import Foundation
import Observation

/// The pattern library, loaded from the server.
@Observable
final class PatternStore {
    private(set) var patterns: [PatternDTO] = []
    private(set) var errorMessage: String?
    private(set) var hasLoaded = false

    func refresh(auth: AuthModel) async {
        do {
            patterns = try await auth.api.patterns()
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

/// Which stash yarn could make a pattern: the same weight, and (when the pattern says how much
/// it needs) enough yardage in that one yarn.
nonisolated enum StashMatch {
    static func fits(weight: String, totalYardage: Int, pattern: YarnWeight, required: Int?) -> Bool {
        guard weight == pattern.rawValue else { return false }
        guard let required, required > 0 else { return true }
        return totalYardage >= required
    }
}
