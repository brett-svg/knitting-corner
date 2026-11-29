import Foundation

/// Standard yarn weight categories, thinnest to thickest, matching the backend's values.
nonisolated enum YarnWeight: String, CaseIterable, Identifiable, Sendable {
    case lace = "Lace"
    case fingering = "Fingering"
    case sport = "Sport"
    case dk = "DK"
    case worsted = "Worsted"
    case aran = "Aran"
    case bulky = "Bulky"

    var id: Self { self }

    /// Sort position, thinnest first. Unknown weights sort last.
    static func rank(of name: String) -> Int {
        allCases.firstIndex { $0.rawValue == name } ?? 9
    }
}
