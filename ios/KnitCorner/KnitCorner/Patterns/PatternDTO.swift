import Foundation

// Patterns as the backend sends them (`GET /api/patterns`, `GET /api/patterns/:id`).
// See lib/data.ts `rowToPattern`.

nonisolated struct PatternDTO: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let name: String
    let designer: String?
    let externalUrl: String?
    /// Storage key, not a URL. Use `pdfUrl`.
    let pdfPath: String?
    var pdfUrl: String?
    let yarnWeight: String?
    let requiredYardage: Int?
    let needleSize: String?
    let notes: String?
    /// A CSS gradient used when there's no cover image.
    let cover: String
    let coverUrl: String?
    let gauge: String?
    let sizes: String?
    let construction: String?
    let techniques: String?
    let garmentType: String?
    let recommendedYarn: String?
    let createdAt: String

    var coverHexes: [String] { Swatch.hexes(fromCSS: cover) }
    var weight: YarnWeight? { yarnWeight.flatMap(YarnWeight.init(rawValue:)) }
    var hasPDF: Bool { pdfUrl != nil || pdfPath != nil }
    var link: URL? {
        guard let externalUrl, let url = URL(string: externalUrl),
              url.scheme == "https" || url.scheme == "http" else { return nil }
        return url
    }
}

nonisolated struct PatternsResponse: Decodable, Sendable {
    let patterns: [PatternDTO]
}

nonisolated struct PatternResponse: Decodable, Sendable {
    let pattern: PatternDTO
}

/// Fields read from a pattern PDF by `POST /api/patterns/extract-from-pdf`. Any may be missing.
nonisolated struct ExtractedPattern: Decodable, Equatable, Sendable {
    var name: String?
    var designer: String?
    var yarnWeight: String?
    var requiredYardage: Int?
    var needleSize: String?
    var gauge: String?
    var sizes: String?
    var construction: String?
    var techniques: String?
    var garmentType: String?
    var recommendedYarn: String?
    var notes: String?

    enum CodingKeys: String, CodingKey {
        case name, designer, gauge, sizes, construction, techniques, notes
        case yarnWeight = "yarn_weight"
        case requiredYardage = "required_yardage"
        case needleSize = "needle_size"
        case garmentType = "garment_type"
        case recommendedYarn = "recommended_yarn"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func text(_ key: CodingKeys) -> String? { (try? c.decodeIfPresent(String.self, forKey: key)) ?? nil }
        name = text(.name); designer = text(.designer); yarnWeight = text(.yarnWeight)
        needleSize = text(.needleSize); gauge = text(.gauge); sizes = text(.sizes)
        construction = text(.construction); techniques = text(.techniques)
        garmentType = text(.garmentType); recommendedYarn = text(.recommendedYarn); notes = text(.notes)
        // The model sometimes answers with a decimal.
        if let n = try? c.decodeIfPresent(Double.self, forKey: .requiredYardage) {
            requiredYardage = Int(n.rounded())
        }
    }

    init() {}
}
