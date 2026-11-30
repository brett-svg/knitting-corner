import Foundation

// Label data as the backend's scan, resolve and save endpoints use it (lib/yarn-label.ts `YarnLabel`).

nonisolated struct YarnLabel: Codable, Equatable, Sendable {
    var brand: String?
    var productLine: String?
    var fiber: String?
    var weightCategory: String?
    var yardage: Int?
    var meters: Int?
    var skeinWeightGrams: Int?
    var colorway: String?
    var dyeLot: String?
    var needleSize: String?
    var swatchHex: String?

    init(brand: String? = nil, productLine: String? = nil, fiber: String? = nil,
         weightCategory: String? = nil, yardage: Int? = nil, meters: Int? = nil,
         skeinWeightGrams: Int? = nil, colorway: String? = nil, dyeLot: String? = nil,
         needleSize: String? = nil, swatchHex: String? = nil) {
        self.brand = brand; self.productLine = productLine; self.fiber = fiber
        self.weightCategory = weightCategory; self.yardage = yardage; self.meters = meters
        self.skeinWeightGrams = skeinWeightGrams; self.colorway = colorway; self.dyeLot = dyeLot
        self.needleSize = needleSize; self.swatchHex = swatchHex
    }

    enum CodingKeys: String, CodingKey {
        case brand, fiber, yardage, meters, colorway
        case productLine = "product_line"
        case weightCategory = "weight_category"
        case skeinWeightGrams = "skein_weight_grams"
        case dyeLot = "dye_lot"
        case needleSize = "needle_size"
        case swatchHex = "swatch_hex"
    }

    /// Numbers may arrive as decimals (the model "reads" 99.7 g); round them.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func number(_ key: CodingKeys) -> Int? {
            (try? c.decodeIfPresent(Double.self, forKey: key)).flatMap { $0 }.map { Int($0.rounded()) }
        }
        brand = try c.decodeIfPresent(String.self, forKey: .brand)
        productLine = try c.decodeIfPresent(String.self, forKey: .productLine)
        fiber = try c.decodeIfPresent(String.self, forKey: .fiber)
        weightCategory = try c.decodeIfPresent(String.self, forKey: .weightCategory)
        yardage = number(.yardage)
        meters = number(.meters)
        skeinWeightGrams = number(.skeinWeightGrams)
        colorway = try c.decodeIfPresent(String.self, forKey: .colorway)
        dyeLot = try c.decodeIfPresent(String.self, forKey: .dyeLot)
        needleSize = try c.decodeIfPresent(String.self, forKey: .needleSize)
        swatchHex = try c.decodeIfPresent(String.self, forKey: .swatchHex)
    }
}

nonisolated struct RavelryYarnDTO: Decodable, Equatable, Sendable {
    let id: Int
    let name: String
    let company: String
}

nonisolated struct RavelryMatchDTO: Decodable, Equatable, Sendable {
    let yarn: RavelryYarnDTO?
    let matchedBy: String
    /// Label keys (snake_case) whose values came from Ravelry.
    let overrides: [String]
}

/// Reply from `/api/scan-yarn-label` and `/api/ravelry/resolve`.
nonisolated struct ResolvedLabelResponse: Decodable, Sendable {
    let label: YarnLabel
    let ravelry: RavelryMatchDTO
}

nonisolated struct SaveYarnRequest: Encodable, Sendable {
    let label: YarnLabel
    let skeins: Int
    /// JPEG data URLs; the server keeps the first as the yarn's photo.
    let images: [String]
    let locationId: String?
    let notes: String?
    let ravelryYarnId: Int?
    /// Save even if it looks like a duplicate.
    let force: Bool
}

nonisolated struct DuplicateYarn: Decodable, Equatable, Sendable {
    let id: String
    let brand: String?
    let productLine: String?
    let colorway: String?
    let dyeLot: String?
    let skeins: Int
}

nonisolated enum SaveYarnResult: Equatable, Sendable {
    case saved(id: String)
    case duplicate(DuplicateYarn)
}
