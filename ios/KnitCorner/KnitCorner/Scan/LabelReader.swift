import CoreGraphics
import FoundationModels
import SwiftUI
import Vision

/// Reads a yarn label from photos.
protocol LabelReader {
    /// False when this device can't read labels itself (no Apple Intelligence, model still downloading).
    var isAvailable: Bool { get }
    func read(_ photos: [CGImage]) async throws -> LabelReading
}

struct LabelReading: Equatable {
    var label: YarnLabel
    /// Everything text recognition found on the photos, used to flag fields to double-check.
    var recognizedText: String
}

extension EnvironmentValues {
    /// Swapped for a fake in UI tests.
    @Entry var labelReader: any LabelReader = OnDeviceLabelReader()
    /// UI tests: pre-fill a drawn sample label photo (the simulator has no camera). False in normal use.
    @Entry var usesSampleLabelPhoto = false
}

/// Reads labels entirely on the iPhone: Vision recognizes the printed text, then Apple's
/// on-device model (Foundation Models) looks at the photo plus that text and fills in a
/// structured label. No photo leaves the phone.
struct OnDeviceLabelReader: LabelReader {
    var isAvailable: Bool { SystemLanguageModel.default.isAvailable }

    func read(_ photos: [CGImage]) async throws -> LabelReading {
        guard let front = photos.first else { return LabelReading(label: YarnLabel(), recognizedText: "") }

        var lines: [String] = []
        for photo in photos {
            let observations = try await RecognizeTextRequest().perform(on: photo)
            lines += observations.compactMap { $0.topCandidates(1).first?.string }
        }
        let text = lines.joined(separator: "\n")

        let session = LanguageModelSession(instructions: Self.instructions)
        let back = photos.dropFirst().first
        let response = try await session.respond(generating: OnDeviceLabel.self) {
            "Read this yarn ball band. Text recognized on it:"
            text.isEmpty ? "(no text recognized)" : text
            Attachment(front)
            if let back {
                Attachment(back)
            }
        }
        return LabelReading(label: response.content.yarnLabel, recognizedText: text)
    }

    private static let instructions = """
        You read yarn labels (ball bands) for a knitter's inventory. Use the recognized text as the \
        source of truth for words and numbers; use the photo for layout and the yarn's color. \
        Leave a field empty, or 0 for numbers, when the label doesn't show it. Never invent a dye lot.
        """
}

/// The structure the on-device model fills in. Empty strings and zeros mean "not on the label".
@Generable
nonisolated struct OnDeviceLabel {
    @Guide(description: "The yarn company, e.g. Malabrigo, Cascade, Lion Brand")
    var brand: String
    @Guide(description: "The yarn's product line name, e.g. Rios, 220, Wool-Ease")
    var productLine: String
    @Guide(description: "Color name, e.g. Azul Profundo")
    var colorway: String
    @Guide(description: "Dye lot code exactly as printed, often after 'Lot' or 'Dye lot'")
    var dyeLot: String
    @Guide(description: "Fiber content, e.g. 100% Superwash Merino Wool")
    var fiber: String
    var weight: OnDeviceWeight
    @Guide(description: "Yards per skein")
    var yards: Int
    @Guide(description: "Meters per skein")
    var meters: Int
    @Guide(description: "Grams per skein")
    var grams: Int
    @Guide(description: "Recommended needle size as printed, e.g. US 7 / 4.5 mm")
    var needleSize: String
    @Guide(description: "Dominant color of the yarn fiber itself, not the label, as #RRGGBB")
    var swatchHex: String

    var yarnLabel: YarnLabel {
        func text(_ s: String) -> String? {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        func number(_ n: Int) -> Int? { n > 0 ? n : nil }
        let hex = Swatch.rgb(swatchHex) != nil ? swatchHex.uppercased() : nil
        return YarnLabel(brand: text(brand), productLine: text(productLine), fiber: text(fiber),
                         weightCategory: weight.yarnWeight?.rawValue, yardage: number(yards),
                         meters: number(meters), skeinWeightGrams: number(grams),
                         colorway: text(colorway), dyeLot: text(dyeLot), needleSize: text(needleSize),
                         swatchHex: hex.map { $0.hasPrefix("#") ? $0 : "#" + $0 })
    }
}

@Generable
nonisolated enum OnDeviceWeight {
    case lace, fingering, sport, dk, worsted, aran, bulky, unknown

    var yarnWeight: YarnWeight? {
        switch self {
        case .lace: .lace
        case .fingering: .fingering
        case .sport: .sport
        case .dk: .dk
        case .worsted: .worsted
        case .aran: .aran
        case .bulky: .bulky
        case .unknown: nil
        }
    }
}
