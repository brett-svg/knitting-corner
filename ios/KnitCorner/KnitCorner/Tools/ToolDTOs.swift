import Foundation

// Tools and storage bins as the backend sends them (`GET /api/tools`, `GET /api/locations`).

nonisolated enum ToolKind: String, Codable, Sendable {
    case needle, hook, notion
}

nonisolated enum NeedleType: String, Codable, CaseIterable, Identifiable, Sendable {
    case circular, interchangeable, dpn, straight
    var id: Self { self }
    var label: String {
        switch self {
        case .circular: String(localized: "Circular")
        case .interchangeable: String(localized: "Interchangeable")
        case .dpn: String(localized: "Double-pointed")
        case .straight: String(localized: "Straight")
        }
    }
}

nonisolated struct NeedleDTO: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let sizeUs: String?
    let sizeMm: Double?
    let type: String?
    let lengthCm: Int?
    let material: String?
    let quantity: Int

    /// "US 6 · 4 mm"
    var sizeText: String { ToolSize.text(us: sizeUs, mm: sizeMm) }

    /// "Circular · 80 cm · Wood"
    var detailText: String {
        [type.flatMap(NeedleType.init(rawValue:))?.label ?? type,
         lengthCm.map { String(localized: "\($0) cm") }, material]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

nonisolated struct HookDTO: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let sizeUs: String?
    let sizeMm: Double?
    let material: String?
    let quantity: Int

    var sizeText: String { ToolSize.text(us: sizeUs, mm: sizeMm) }
}

nonisolated struct NotionDTO: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let name: String
    let quantity: Int
}

nonisolated struct ToolsResponse: Decodable, Sendable {
    let needles: [NeedleDTO]
    let hooks: [HookDTO]
    let notions: [NotionDTO]
}

/// A storage bin with a summary of the yarn filed in it.
nonisolated struct BinDTO: Decodable, Equatable, Sendable, Identifiable {
    struct Yarn: Decodable, Equatable, Sendable, Hashable {
        let brand: String
        let productLine: String
        let colorway: String
        let weight: String
        let skeins: Int
    }

    let id: String
    let name: String
    let yarns: [Yarn]

    var skeins: Int { yarns.reduce(0) { $0 + $1.skeins } }
}

nonisolated struct BinsResponse: Decodable, Sendable {
    let locations: [BinDTO]
}

/// Standard needle and hook sizes, so adding one is a pick from a list rather than typing.
nonisolated enum ToolSize {
    struct Size: Hashable, Identifiable, Sendable {
        let mm: Double
        let us: String
        var id: Double { mm }
        var label: String { ToolSize.text(us: us, mm: mm) }
    }

    static let needles: [Size] = [
        (2.0, "US 0"), (2.25, "US 1"), (2.75, "US 2"), (3.25, "US 3"), (3.5, "US 4"), (3.75, "US 5"),
        (4.0, "US 6"), (4.5, "US 7"), (5.0, "US 8"), (5.5, "US 9"), (6.0, "US 10"), (6.5, "US 10.5"),
        (8.0, "US 11"), (9.0, "US 13"), (10.0, "US 15"), (12.75, "US 17"), (15.0, "US 19"),
        (19.0, "US 35"), (25.0, "US 50"),
    ].map { Size(mm: $0.0, us: $0.1) }

    static let hooks: [Size] = [
        (2.25, "B/1"), (2.75, "C/2"), (3.25, "D/3"), (3.5, "E/4"), (3.75, "F/5"), (4.0, "G/6"),
        (4.5, "7"), (5.0, "H/8"), (5.5, "I/9"), (6.0, "J/10"), (6.5, "K/10½"), (8.0, "L/11"),
        (9.0, "M/13"), (10.0, "N/15"), (15.0, "P/Q"), (16.0, "Q"), (19.0, "S"),
    ].map { Size(mm: $0.0, us: $0.1) }

    static func text(us: String?, mm: Double?) -> String {
        let metric = mm.map { "\($0.formatted(.number.precision(.fractionLength(0...2)))) mm" }
        return [us, metric].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// What `POST /api/tools` takes. Unused fields are left out of the JSON.
nonisolated struct NewTool: Encodable, Sendable {
    let kind: ToolKind
    var quantity = 1
    var sizeUs: String?
    var sizeMm: Double?
    var type: String?
    var lengthCm: Int?
    var material: String?
    var name: String?
}
