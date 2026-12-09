import Foundation

// "Count a batch": scan sessions on the server (lib/sessions.ts). Each photo becomes an item
// the server reads in the background; accepted items are added to the stash on commit.

nonisolated enum BatchItemStatus: String, Decodable, Sendable {
    case captured, extracting, extracted, failed, accepted, discarded, committed

    var isReading: Bool { self == .captured || self == .extracting }
}

nonisolated struct BatchItemDTO: Decodable, Identifiable, Equatable, Sendable {
    struct Match: Decodable, Equatable, Sendable {
        let id: String
        let brand: String?
        let productLine: String?
        let colorway: String?
        let skeins: Int
    }

    let id: String
    let seq: Int
    let status: BatchItemStatus
    let imageUrls: [String]
    let label: YarnLabel?
    let skeins: Int
    let match: Match?
    let mergeIntoMatch: Bool
    let locationId: String?
    let notes: String?
    let error: String?

    /// Enough read from the label to be worth adding: a brand, yarn name or colorway.
    var hasUsableLabel: Bool {
        [label?.brand, label?.productLine, label?.colorway].contains { !($0 ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
    }

    var name: YarnName {
        YarnName(brand: label?.brand ?? "", productLine: label?.productLine ?? "", colorway: label?.colorway ?? "")
    }
}

nonisolated struct BatchDTO: Decodable, Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let status: String
    let defaultLocationId: String?
    let createdAt: String
    let counts: [String: Int]

    var isCommitted: Bool { status == "committed" }
    var total: Int { counts["total"] ?? 0 }
    var skeins: Int { counts["skeins"] ?? 0 }
}

/// What can change on an item. Fields left nil aren't sent, with two exceptions so that clearing
/// works: every key of `label` is sent (null clears it), and so is `locationId` when
/// `setsLocation` is true (null takes the item out of any bin).
nonisolated struct BatchItemUpdate: Encodable, Sendable {
    var label: YarnLabel?
    var skeins: Int?
    var incrementSkeins: Int?
    var status: String?
    var mergeIntoMatch: Bool?
    var locationId: String?
    var setsLocation = false
    var notes: String?
    var retry: Bool?

    private enum Keys: String, CodingKey {
        case label, skeins, incrementSkeins, status, mergeIntoMatch, locationId, notes, retry
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        if let label { try c.encode(FullLabel(label: label), forKey: .label) }
        try c.encodeIfPresent(skeins, forKey: .skeins)
        try c.encodeIfPresent(incrementSkeins, forKey: .incrementSkeins)
        try c.encodeIfPresent(status, forKey: .status)
        try c.encodeIfPresent(mergeIntoMatch, forKey: .mergeIntoMatch)
        if setsLocation { try c.encode(locationId, forKey: .locationId) } else { try c.encodeIfPresent(locationId, forKey: .locationId) }
        try c.encodeIfPresent(notes, forKey: .notes)
        try c.encodeIfPresent(retry, forKey: .retry)
    }

    /// A label with every key present: the server only changes the keys it's sent.
    private struct FullLabel: Encodable {
        let label: YarnLabel
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: YarnLabel.CodingKeys.self)
            try c.encode(label.brand, forKey: .brand)
            try c.encode(label.productLine, forKey: .productLine)
            try c.encode(label.fiber, forKey: .fiber)
            try c.encode(label.weightCategory, forKey: .weightCategory)
            try c.encode(label.yardage, forKey: .yardage)
            try c.encode(label.meters, forKey: .meters)
            try c.encode(label.skeinWeightGrams, forKey: .skeinWeightGrams)
            try c.encode(label.colorway, forKey: .colorway)
            try c.encode(label.dyeLot, forKey: .dyeLot)
            try c.encode(label.needleSize, forKey: .needleSize)
            try c.encode(label.swatchHex, forKey: .swatchHex)
        }
    }
}

nonisolated struct BatchCommitResult: Decodable, Sendable {
    let inserted: Int
    let merged: Int
    let skipped: Int
}

extension APIClient {
    func batches() async throws -> [BatchDTO] {
        struct Reply: Decodable { let sessions: [BatchDTO] }
        let reply: Reply = try await send("GET", "api/sessions")
        return reply.sessions
    }

    func createBatch(defaultBin: String?) async throws -> String {
        struct Body: Encodable { let defaultLocationId: String? }
        struct Created: Decodable { let id: String }
        let created: Created = try await send("POST", "api/sessions", body: Body(defaultLocationId: defaultBin))
        return created.id
    }

    func batch(id: String) async throws -> (BatchDTO, [BatchItemDTO]) {
        struct Reply: Decodable { let session: BatchDTO; let items: [BatchItemDTO] }
        let reply: Reply = try await send("GET", "api/sessions/\(id)")
        return (reply.session, reply.items)
    }

    func deleteBatch(id: String) async throws {
        try await sendExpectingOK("DELETE", "api/sessions/\(id)")
    }

    /// Adds a photographed skein; the server reads it in the background.
    func addBatchItem(_ photo: LabelPhoto, to batchID: String, bin: String?) async throws {
        struct Body: Encodable { let images: [String]; let skeins: Int; let locationId: String? }
        struct Created: Decodable { let id: String }
        let _: Created = try await send("POST", "api/sessions/\(batchID)/items",
                                        body: Body(images: [photo.dataURL], skeins: 1, locationId: bin))
    }

    func updateBatchItem(_ itemID: String, in batchID: String, _ update: BatchItemUpdate) async throws {
        try await sendExpectingOK("PATCH", "api/sessions/\(batchID)/items/\(itemID)", body: update)
    }

    func deleteBatchItem(_ itemID: String, in batchID: String) async throws {
        try await sendExpectingOK("DELETE", "api/sessions/\(batchID)/items/\(itemID)")
    }

    func commitBatch(id: String) async throws -> BatchCommitResult {
        try await send("POST", "api/sessions/\(id)/commit")
    }
}
