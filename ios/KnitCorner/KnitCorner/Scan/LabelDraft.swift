import Foundation

/// The fields on the review form.
enum LabelField: String, CaseIterable, Hashable {
    case brand, productLine, colorway, dyeLot, fiber, weight, yardage, meters, grams, needleSize

    /// The backend's key for this field, as used in Ravelry's `overrides` list.
    var serverKey: String {
        switch self {
        case .brand: "brand"
        case .productLine: "product_line"
        case .colorway: "colorway"
        case .dyeLot: "dye_lot"
        case .fiber: "fiber"
        case .weight: "weight_category"
        case .yardage: "yardage"
        case .meters: "meters"
        case .grams: "skein_weight_grams"
        case .needleSize: "needle_size"
        }
    }
}

/// What the person is editing before saving. Numbers are kept as text so a field can be blank.
struct LabelDraft: Equatable {
    var brand = ""
    var productLine = ""
    var colorway = ""
    var dyeLot = ""
    var fiber = ""
    var needleSize = ""
    var weight: YarnWeight?
    var yardage = ""
    var meters = ""
    var grams = ""
    var swatchHex: String?
    var skeins = 1
    var locationID: String?
    var notes = ""

    init() {}

    init(_ label: YarnLabel) {
        apply(label)
    }

    /// Fills in the label fields, leaving skeins, bin and notes as they are.
    mutating func apply(_ label: YarnLabel) {
        brand = label.brand ?? ""
        productLine = label.productLine ?? ""
        colorway = label.colorway ?? ""
        dyeLot = label.dyeLot ?? ""
        fiber = label.fiber ?? ""
        needleSize = label.needleSize ?? ""
        weight = label.weightCategory.flatMap(YarnWeight.init(rawValue:))
        yardage = label.yardage.map(String.init) ?? ""
        meters = label.meters.map(String.init) ?? ""
        grams = label.skeinWeightGrams.map(String.init) ?? ""
        swatchHex = label.swatchHex
    }

    var label: YarnLabel {
        func text(_ s: String) -> String? {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        func number(_ s: String) -> Int? {
            Int(s.filter(\.isNumber)).flatMap { $0 >= 0 ? $0 : nil }
        }
        return YarnLabel(brand: text(brand), productLine: text(productLine), fiber: text(fiber),
                         weightCategory: weight?.rawValue, yardage: number(yardage),
                         meters: number(meters), skeinWeightGrams: number(grams),
                         colorway: text(colorway), dyeLot: text(dyeLot),
                         needleSize: text(needleSize), swatchHex: swatchHex)
    }

    /// Enough to find it again in the stash.
    var canSave: Bool {
        let l = label
        return l.brand != nil || l.productLine != nil || l.colorway != nil
    }

    /// Fields with a value the label's recognized text doesn't contain: the reader may have
    /// guessed or misread them, so the form asks the person to check.
    static func unconfirmedFields(in label: YarnLabel, recognizedText: String) -> Set<LabelField> {
        let haystack = normalize(recognizedText)
        guard !haystack.isEmpty else { return [] }
        let values: [(LabelField, String?)] = [
            (.brand, label.brand), (.productLine, label.productLine), (.colorway, label.colorway),
            (.dyeLot, label.dyeLot), (.fiber, label.fiber), (.weight, label.weightCategory),
            (.yardage, label.yardage.map(String.init)), (.meters, label.meters.map(String.init)),
            (.grams, label.skeinWeightGrams.map(String.init)), (.needleSize, label.needleSize),
        ]
        var unconfirmed = Set<LabelField>()
        for (field, value) in values {
            guard let value, !normalize(value).isEmpty else { continue }
            if !haystack.contains(normalize(value)) { unconfirmed.insert(field) }
        }
        return unconfirmed
    }

    /// Lowercase letters and digits only, so "Tosh Merino-Light" matches "TOSH MERINO LIGHT".
    private static func normalize(_ s: String) -> String {
        String(s.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }
}
