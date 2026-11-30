import Foundation

/// The fields that changed in an editor, keyed the way the server's PATCH endpoints take them.
/// A cleared field is sent as `null`; fields not in the patch are left alone.
nonisolated struct FieldPatch: Encodable, Equatable, Sendable {
    enum Value: Equatable, Sendable {
        case text(String)
        case number(Int)
        case decimal(Double)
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
            case .decimal(let d): try container.encode(d, forKey: k)
            case .null: try container.encodeNil(forKey: k)
            }
        }
    }
}
