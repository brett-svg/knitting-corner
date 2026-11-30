import Foundation
import SwiftData

/// The phone's offline copy of one yarn, kept in step with the server by `StashSync`.
///
/// `@Model` makes this a SwiftData record stored on the device. The extra fields
/// (`weightRank`, `searchText`, section keys) exist so queries can filter, sort and group
/// without loading everything into memory.
@Model
final class StashYarn {
    @Attribute(.unique) var id: String
    var brand: String
    var productLine: String
    var colorway: String
    var dyeLot: String
    var fiber: String
    var weight: String
    var weightRank: Int
    var yardage: Int
    var meters: Int
    var skeinGrams: Int
    var needleSize: String = ""
    var skeins: Int
    var totalYardage: Int
    var swatchHexes: [String]
    var hue: Double
    var imagePath: String?
    var locationID: String?
    var locationName: String
    var reserved: Bool
    var notes: String?
    var addedAt: Date
    /// Lowercased brand, line, colorway, fiber, weight, dye lot and bin, for search.
    var searchText: String
    /// Section keys for grouped queries. Weight keys start with their rank so sections
    /// come out thinnest-first; use `SectionTitle.display(_:)` to show them.
    var weightSection: String
    var locationSection: String
    /// The same value for every yarn: "no grouping" is one section.
    var noSection: String = ""

    init(_ dto: YarnDTO) {
        id = dto.id
        brand = ""; productLine = ""; colorway = ""; dyeLot = ""; fiber = ""; weight = ""
        weightRank = 9; yardage = 0; meters = 0; skeinGrams = 0; skeins = 0; totalYardage = 0
        swatchHexes = []; hue = 2; locationName = ""; reserved = false; addedAt = .distantPast
        searchText = ""; weightSection = ""; locationSection = ""
        update(from: dto)
    }

    func update(from dto: YarnDTO) {
        brand = dto.brand
        productLine = dto.productLine
        colorway = dto.colorway
        dyeLot = dto.dyeLot
        fiber = dto.fiber
        weight = dto.weight
        weightRank = YarnWeight.rank(of: dto.weight)
        yardage = dto.yardage
        meters = dto.meters
        skeinGrams = dto.skeinGrams
        needleSize = dto.needleSize ?? ""
        skeins = dto.skeins
        totalYardage = dto.yardage * dto.skeins
        swatchHexes = Swatch.hexes(fromCSS: dto.swatch)
        hue = Swatch.hue(of: swatchHexes)
        imagePath = dto.imageUrl
        locationID = dto.locationId
        locationName = dto.locationName ?? ""
        reserved = dto.reserved ?? false
        notes = dto.notes
        addedAt = dto.addedAtIso.flatMap(Self.parseDate) ?? addedAt
        searchText = [dto.brand, dto.productLine, dto.colorway, dto.fiber, dto.weight,
                      dto.dyeLot, dto.locationName ?? ""]
            .joined(separator: " ").lowercased()
        weightSection = "\(weightRank)|\(dto.weight.isEmpty ? "Other" : dto.weight)"
        locationSection = dto.locationName ?? ""
    }

    /// "Brand Line", or whichever part exists.
    var title: String {
        [brand, productLine].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func parseDate(_ iso: String) -> Date? {
        try? Date(iso, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }
}

/// Section keys are stored in sortable form; this turns them back into headings.
enum SectionTitle {
    static func display(_ key: String, grouping: StashGrouping) -> String {
        switch grouping {
        case .none: ""
        case .weight: key.split(separator: "|", maxSplits: 1).last.map(String.init) ?? key
        case .location: key.isEmpty ? String(localized: "Not in a bin") : key
        }
    }
}
