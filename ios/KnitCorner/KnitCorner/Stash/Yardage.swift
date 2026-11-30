import Foundation

/// Yarn lengths and "is there enough?" verdicts, worded as on the website.
nonisolated enum Yardage {
    /// "1,260 yds"
    static func text(_ yards: Int) -> String {
        String(localized: "\(yards.formatted()) yds")
    }

    enum Fit: Equatable {
        /// At least 10% more than needed: room for a swatch, mistakes or a bigger size.
        case plenty
        /// Covers it, without that buffer.
        case justEnough
        /// This many yards short.
        case short(Int)
    }

    /// Nil when the pattern doesn't say how much it needs.
    static func fit(available: Int, required: Int?) -> Fit? {
        guard let required, required > 0 else { return nil }
        if Double(available) >= Double(required) * 1.1 { return .plenty }
        if available >= required { return .justEnough }
        return .short(required - available)
    }

    static func describe(_ fit: Fit, required: Int) -> String {
        switch fit {
        case .plenty:
            String(localized: "Plenty: the pattern needs \(text(required)).")
        case .justEnough:
            String(localized: "Just enough: the pattern needs \(text(required)), with no spare.")
        case .short(let missing):
            String(localized: "\(text(missing)) short of the \(text(required)) the pattern calls for.")
        }
    }
}
