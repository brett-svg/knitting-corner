import Foundation

/// The fields of a yarn that changed in the editor, keyed the way `PATCH /api/yarns/:id` takes them.
/// A cleared field is sent as `null`.
nonisolated struct YarnPatch: Encodable, Equatable, Sendable {
    enum Value: Equatable, Sendable {
        case text(String)
        case number(Int)
        case null
    }

    private(set) var fields: [String: Value] = [:]

    var isEmpty: Bool { fields.isEmpty }

    subscript(key: String) -> Value? { fields[key] }

    mutating func set(_ key: String, _ value: Value) { fields[key] = value }

    private struct Key: CodingKey {
        let stringValue: String
        init(stringValue: String) { self.stringValue = stringValue }
        var intValue: Int? { nil }
        init?(intValue: Int) { nil }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        for (key, value) in fields {
            let k = Key(stringValue: key)
            switch value {
            case .text(let s): try container.encode(s, forKey: k)
            case .number(let n): try container.encode(n, forKey: k)
            case .null: try container.encodeNil(forKey: k)
            }
        }
    }
}

extension LabelDraft {
    /// The form prefilled from a yarn in the stash, for editing it.
    init(_ yarn: StashYarn) {
        self.init()
        func number(_ n: Int) -> String { n > 0 ? String(n) : "" }
        brand = yarn.brand
        productLine = yarn.productLine
        colorway = yarn.colorway
        dyeLot = yarn.dyeLot
        fiber = yarn.fiber
        needleSize = yarn.needleSize
        weight = YarnWeight(rawValue: yarn.weight)
        yardage = number(yarn.yardage)
        meters = number(yarn.meters)
        grams = number(yarn.skeinGrams)
        skeins = yarn.skeins
        locationID = yarn.locationID
        notes = yarn.notes ?? ""
    }

    /// What changed since `original`, compared after trimming, so retyping a value
    /// (or adding a stray space) doesn't count as a change.
    func patch(from original: LabelDraft) -> YarnPatch {
        var patch = YarnPatch()
        let old = original.label, new = label

        func text(_ field: LabelField, _ path: KeyPath<YarnLabel, String?>) {
            if old[keyPath: path] != new[keyPath: path] {
                patch.set(field.serverKey, new[keyPath: path].map(YarnPatch.Value.text) ?? .null)
            }
        }
        func number(_ field: LabelField, _ path: KeyPath<YarnLabel, Int?>) {
            if old[keyPath: path] != new[keyPath: path] {
                patch.set(field.serverKey, new[keyPath: path].map(YarnPatch.Value.number) ?? .null)
            }
        }

        text(.brand, \.brand)
        text(.productLine, \.productLine)
        text(.colorway, \.colorway)
        text(.dyeLot, \.dyeLot)
        text(.fiber, \.fiber)
        text(.weight, \.weightCategory)
        text(.needleSize, \.needleSize)
        number(.yardage, \.yardage)
        number(.meters, \.meters)
        number(.grams, \.skeinWeightGrams)

        if skeins != original.skeins { patch.set("skeins", .number(skeins)) }
        if locationID != original.locationID {
            patch.set("storage_location_id", locationID.map(YarnPatch.Value.text) ?? .null)
        }
        let oldNotes = original.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let newNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if oldNotes != newNotes { patch.set("notes", newNotes.isEmpty ? .null : .text(newNotes)) }
        return patch
    }
}
