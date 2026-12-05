import Foundation

// "What can I make?": GET /api/suggestions (Ravelry) plus matches from the person's own patterns.
// See lib/suggestions.ts and lib/pattern-suggestions.ts on the server.

nonisolated struct SuggestionDTO: Decodable, Identifiable, Equatable, Sendable {
    let id: Int
    let name: String
    let url: String
    let designer: String?
    let photo: String?
    let yardage: Int?
    let yardageMax: Int?
    let weight: String?
    let gauge: String?
    let needles: [String]
    let free: Bool
    let price: Double?
    let currencySymbol: String?
    /// "yarn": the pattern lists this exact yarn; "weight": same weight, fits the yardage.
    let match: String

    var link: URL? {
        guard let u = URL(string: url), u.scheme == "https" || u.scheme == "http" else { return nil }
        return u
    }

    var photoURL: URL? { photo.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil } }

    /// "300–550 yds"
    var yardageText: String? {
        guard let yardage else { return nil }
        if let yardageMax, yardageMax > yardage {
            return "\(yardage.formatted())–\(Yardage.text(yardageMax))"
        }
        return Yardage.text(yardage)
    }

    var priceText: String {
        if free { return String(localized: "Free") }
        if let price { return "\(currencySymbol ?? "$")\(price.formatted(.number.precision(.fractionLength(2))))" }
        return ""
    }

    /// What a saved copy in the pattern library looks like.
    @MainActor var asPatternFields: PatternFields {
        var f = PatternFields()
        f.name = name
        f.designer = designer ?? ""
        f.externalURL = url
        f.weight = weight.flatMap(YarnWeight.init(rawValue:))
        f.requiredYardage = yardage.map(String.init) ?? ""
        f.gauge = gauge ?? ""
        f.needleSize = needles.joined(separator: ", ")
        return f
    }
}

nonisolated struct SuggestionsResponse: Decodable, Sendable {
    let enabled: Bool
    let suggestions: [SuggestionDTO]
}

nonisolated enum Craft: String, CaseIterable, Identifiable, Sendable {
    case knitting, crochet, any
    var id: Self { self }
    var label: String {
        switch self {
        case .knitting: String(localized: "Knitting")
        case .crochet: String(localized: "Crochet")
        case .any: String(localized: "Any Craft")
        }
    }
}

/// Item types the server can filter by (lib/suggestions.ts PATTERN_TYPES).
nonisolated enum PatternType: String, CaseIterable, Identifiable, Sendable {
    case hat, cowl, scarf, shawlWrap = "shawl-wrap", sweater, socks, hands, blanket
    var id: Self { self }
    var label: String {
        switch self {
        case .hat: String(localized: "Hats")
        case .cowl: String(localized: "Cowls")
        case .scarf: String(localized: "Scarves")
        case .shawlWrap: String(localized: "Shawls")
        case .sweater: String(localized: "Sweaters")
        case .socks: String(localized: "Socks")
        case .hands: String(localized: "Mittens & Gloves")
        case .blanket: String(localized: "Blankets")
        }
    }
}

nonisolated enum MakeMatch {
    /// Saved patterns of this weight (or with none given) that need no more than is on hand,
    /// biggest first. Same rule as the website's libraryMatches.
    static func library(_ patterns: [PatternDTO], weight: YarnWeight, yardsOnHand: Int) -> [PatternDTO] {
        patterns
            .filter { p in
                if let w = p.weight, w != weight { return false }
                if let need = p.requiredYardage, need > yardsOnHand { return false }
                return true
            }
            .sorted { ($0.requiredYardage ?? 0) > ($1.requiredYardage ?? 0) }
    }
}

extension APIClient {
    func suggestions(yarnIDs: [String], craft: Craft, type: PatternType?, freeOnly: Bool) async throws -> SuggestionsResponse {
        var query = "yarns=\(yarnIDs.joined(separator: ","))&craft=\(craft.rawValue)"
        if let type { query += "&type=\(type.rawValue)" }
        if freeOnly { query += "&free=1" }
        return try await send("GET", "api/suggestions?\(query)")
    }
}
