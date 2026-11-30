import Foundation

/// The values on the add/edit pattern form. Numbers are text so a field can be blank.
struct PatternFields: Equatable {
    var name = ""
    var designer = ""
    var externalURL = ""
    var weight: YarnWeight?
    var requiredYardage = ""
    var needleSize = ""
    var gauge = ""
    var sizes = ""
    var construction = ""
    var techniques = ""
    var garmentType = ""
    var recommendedYarn = ""
    var notes = ""

    init() {}

    init(_ pattern: PatternDTO) {
        name = pattern.name
        designer = pattern.designer ?? ""
        externalURL = pattern.externalUrl ?? ""
        weight = pattern.weight
        requiredYardage = pattern.requiredYardage.map(String.init) ?? ""
        needleSize = pattern.needleSize ?? ""
        gauge = pattern.gauge ?? ""
        sizes = pattern.sizes ?? ""
        construction = pattern.construction ?? ""
        techniques = pattern.techniques ?? ""
        garmentType = pattern.garmentType ?? ""
        recommendedYarn = pattern.recommendedYarn ?? ""
        notes = pattern.notes ?? ""
    }

    private static let textFields: [WritableKeyPath<PatternFields, String>] = [
        \.name, \.designer, \.externalURL, \.requiredYardage, \.needleSize, \.gauge, \.sizes,
        \.construction, \.techniques, \.garmentType, \.recommendedYarn, \.notes,
    ]

    /// Takes back what one PDF filled in (`before` → `after`), leaving anything edited since.
    /// Used when a different PDF is chosen, so its details replace the first one's.
    mutating func undoFill(before: PatternFields, after: PatternFields) {
        for field in Self.textFields where self[keyPath: field] == after[keyPath: field] {
            self[keyPath: field] = before[keyPath: field]
        }
        if weight == after.weight { weight = before.weight }
    }

    /// Fills in what the PDF reader found, keeping anything already typed.
    mutating func fillBlanks(from e: ExtractedPattern) {
        func fill(_ field: inout String, _ value: String?) {
            if field.trimmingCharacters(in: .whitespaces).isEmpty, let value { field = value }
        }
        fill(&name, e.name); fill(&designer, e.designer); fill(&needleSize, e.needleSize)
        fill(&gauge, e.gauge); fill(&sizes, e.sizes); fill(&construction, e.construction)
        fill(&techniques, e.techniques); fill(&garmentType, e.garmentType)
        fill(&recommendedYarn, e.recommendedYarn); fill(&notes, e.notes)
        fill(&requiredYardage, e.requiredYardage.map(String.init))
        if weight == nil { weight = e.yarnWeight.flatMap(YarnWeight.init(rawValue:)) }
    }

    private static func text(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    private var yardage: Int? { Int(requiredYardage.filter(\.isNumber)) }

    /// What's missing or wrong before it can be saved, or nil. The link is only checked when it
    /// changed, so an older pattern saved on the website with a bare link can still be edited.
    func problem(since original: PatternFields? = nil) -> String? {
        if Self.text(name) == nil { return String(localized: "Give the pattern a name.") }
        if externalURL != original?.externalURL, let link = Self.text(externalURL),
           URL(string: link)?.scheme?.hasPrefix("http") != true {
            return String(localized: "The link should start with https://")
        }
        return nil
    }

    /// Server field names and values, shared by create (form fields) and edit (patch).
    private var values: [(String, String?)] {
        [("name", Self.text(name)), ("designer", Self.text(designer)),
         ("external_url", Self.text(externalURL)), ("yarn_weight", weight?.rawValue),
         ("needle_size", Self.text(needleSize)), ("gauge", Self.text(gauge)), ("sizes", Self.text(sizes)),
         ("construction", Self.text(construction)), ("techniques", Self.text(techniques)),
         ("garment_type", Self.text(garmentType)), ("recommended_yarn", Self.text(recommendedYarn)),
         ("notes", Self.text(notes))]
    }

    var formValues: [(String, String?)] {
        values + [("required_yardage", yardage.map(String.init))]
    }

    /// Only what changed since `original`.
    func patch(from original: PatternFields) -> FieldPatch {
        var patch = FieldPatch()
        for ((key, new), (_, old)) in zip(values, original.values) where new != old {
            patch.set(key, new.map(FieldPatch.Value.text) ?? .null)
        }
        if yardage != original.yardage {
            patch.set("required_yardage", yardage.map(FieldPatch.Value.number) ?? .null)
        }
        return patch
    }
}
