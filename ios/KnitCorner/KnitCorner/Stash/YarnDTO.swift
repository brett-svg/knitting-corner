import Foundation

// Yarn as the backend sends it (`GET /api/yarns`, `GET /api/yarns/:id`). See lib/data.ts `rowToYarn`.

nonisolated struct YarnDTO: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let brand: String
    let productLine: String
    let colorway: String
    let dyeLot: String
    let fiber: String
    let weight: String
    let yardage: Int
    let meters: Int
    let skeinGrams: Int
    let skeins: Int
    /// A CSS gradient approximating the colorway, e.g. `linear-gradient(135deg,#A7F3D0 0%,…)`.
    let swatch: String
    /// Relative path such as `/api/files/…`; needs the Bearer token to load.
    let imageUrl: String?
    let locationId: String?
    let locationName: String?
    let reserved: Bool?
    let notes: String?
    let addedAtIso: String?
    /// Missing from servers older than the edit screen, hence optional and last.
    var needleSize: String?
}

nonisolated struct StorageLocationDTO: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let name: String
}

nonisolated struct YarnsResponse: Decodable, Sendable {
    let yarns: [YarnDTO]
    let locations: [StorageLocationDTO]
}

/// A project that uses a given yarn, as listed on the yarn's detail screen.
nonisolated struct ProjectSummary: Decodable, Equatable, Sendable, Identifiable {
    let id: String
    let name: String
    let status: String
    let progress: Double
}

nonisolated struct YarnDetailResponse: Decodable, Sendable {
    let yarn: YarnDTO
    let projects: [ProjectSummary]
}
