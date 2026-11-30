import CoreGraphics
import UIKit
import Foundation
import Testing
@testable import KnitCorner

/// A reader that returns a fixed result, or throws, without any AI.
private struct StubReader: LabelReader {
    var isAvailable = true
    var result: Result<LabelReading, Error>
    func read(_ photos: [CGImage]) async throws -> LabelReading { try result.get() }
}

private struct ReaderFailure: Error {}

@MainActor
struct LabelDraftTests {
    @Test func roundTripsALabel() {
        let label = YarnLabel(brand: "Cascade", productLine: "220", fiber: "Wool", weightCategory: "Worsted",
                              yardage: 220, meters: 201, skeinWeightGrams: 100, colorway: "Sage", dyeLot: "7")
        var draft = LabelDraft(label)
        #expect(draft.weight == .worsted)
        #expect(draft.yardage == "220")
        draft.skeins = 3
        #expect(draft.label == label)
    }

    @Test func blankAndJunkFieldsBecomeNil() {
        var draft = LabelDraft()
        draft.brand = "  "
        draft.yardage = "about 200 yds"
        draft.meters = ""
        #expect(draft.label.brand == nil)
        #expect(draft.label.yardage == 200)
        #expect(draft.label.meters == nil)
        #expect(!draft.canSave)
        draft.colorway = "Sage"
        #expect(draft.canSave)
    }

    @Test func flagsValuesNotFoundInTheLabelText() {
        let label = YarnLabel(brand: "Tosh", productLine: "Merino Light", weightCategory: "Fingering",
                              yardage: 420, colorway: "Ginger", dyeLot: "X9")
        let text = "MADELINETOSH tosh merino-light 420 yards fingering"
        let flagged = LabelDraft.unconfirmedFields(in: label, recognizedText: text)
        #expect(flagged == [.colorway, .dyeLot])
        #expect(LabelDraft.unconfirmedFields(in: label, recognizedText: "").isEmpty)
    }

    @Test func decodesServerLabelsWithDecimalNumbers() throws {
        let json = #"{"brand":"Drops","product_line":"Kid-Silk","yardage":229.7,"meters":null,"skein_weight_grams":25}"#
        let label = try JSONDecoder().decode(YarnLabel.self, from: Data(json.utf8))
        #expect(label.productLine == "Kid-Silk")
        #expect(label.yardage == 230)
        #expect(label.meters == nil)
        let encoded = String(decoding: try JSONEncoder().encode(label), as: UTF8.self)
        #expect(encoded.contains(#""product_line":"Kid-Silk""#))
    }
}

@MainActor
struct LabelScannerTests {
    private let resolved = StubTransport.Reply(status: 200, json: """
        {"label":{"brand":"Malabrigo Yarn","product_line":"Rios","fiber":"100% Merino","weight_category":"Worsted",
         "yardage":210,"meters":192,"skein_weight_grams":100,"colorway":"Azul","dye_lot":null},
         "ravelry":{"yarn":{"id":42,"name":"Rios","company":"Malabrigo Yarn"},"matchedBy":"auto","overrides":["brand","fiber"]}}
        """)

    private func scanner() -> LabelScanner {
        let s = LabelScanner()
        s.front = LabelPhoto(UITestImage.make())
        return s
    }

    private let reading = LabelReading(
        label: YarnLabel(brand: "Malabrigo", productLine: "Rios", colorway: "Azul"),
        recognizedText: "MALABRIGO RIOS")

    @Test func readsOnDeviceThenMatchesOnRavelry() async throws {
        let stub = StubTransport(["/api/ravelry/resolve": resolved])
        let s = scanner()
        await s.read(api: stub.client(token: "t"), reader: StubReader(result: .success(reading)))

        #expect(s.phase == .reviewing)
        #expect(s.source == .onDevice)
        #expect(s.draft.brand == "Malabrigo Yarn")
        #expect(s.ravelryMatch?.id == 42)
        #expect(s.fromRavelry == [.brand, .fiber])
        #expect(s.unconfirmed == [.colorway])  // "Azul" isn't in the recognized text
        // Only the label text went to the server, no photo.
        let body = try #require(stub.requests.first?.httpBody)
        #expect(!String(decoding: body, as: UTF8.self).contains("data:image"))
    }

    @Test func keepsTheOnDeviceReadingWhenRavelryIsUnavailable() async {
        let stub = StubTransport()  // 404 for everything, like a server without the endpoint
        let s = scanner()
        await s.read(api: stub.client(token: "t"), reader: StubReader(result: .success(reading)))

        #expect(s.phase == .reviewing)
        #expect(s.source == .onDevice)
        #expect(s.draft.brand == "Malabrigo")
        #expect(s.ravelryMatch == nil)
        #expect(s.errorMessage == nil)
    }

    @Test func fallsBackToTheServerWhenThePhoneCantRead() async throws {
        let stub = StubTransport(["/api/scan-yarn-label": resolved])
        for reader in [StubReader(isAvailable: false, result: .success(reading)),
                       StubReader(result: .failure(ReaderFailure())),
                       StubReader(result: .success(LabelReading(label: YarnLabel(), recognizedText: "")))] {
            let s = scanner()
            await s.read(api: stub.client(token: "t"), reader: reader)
            #expect(s.source == .claude)
            #expect(s.draft.productLine == "Rios")
        }
        let body = try #require(stub.requests.last?.httpBody)
        #expect(String(decoding: body, as: UTF8.self).contains(#"data:image\/jpeg;base64,"#))
    }

    @Test func offersManualEntryWhenEverythingFails() async {
        let stub = StubTransport(failWith: .notConnectedToInternet)
        let s = scanner()
        await s.read(api: stub.client(token: "t"), reader: StubReader(isAvailable: false, result: .success(reading)))
        #expect(s.phase == .reviewing)
        #expect(s.source == .manual)
        #expect(s.errorMessage != nil)
    }

    @Test func savesAndHandlesDuplicates() async throws {
        let duplicateReply = StubTransport.Reply(status: 409, json: """
            {"duplicate":{"id":"y1","brand":"Malabrigo","productLine":"Rios","colorway":"Azul","dyeLot":"",
             "skeins":2,"swatch":"","imageUrl":null},"incomingSkeins":3}
            """)
        let stub = StubTransport(["/api/yarns": duplicateReply,
                                  "/api/yarns/y1": .init(status: 200, json: #"{"ok":true}"#)])
        let s = scanner()
        s.enterManually()
        s.draft.brand = "Malabrigo"
        s.draft.skeins = 3
        await s.save(api: stub.client(token: "t"))
        #expect(s.duplicate?.id == "y1")
        #expect(s.phase == .reviewing)

        await s.addToDuplicate(api: stub.client(token: "t"))
        #expect(s.phase == .saved(skeins: 3, merged: true))
        let patch = try #require(stub.requests.last)
        #expect(patch.httpMethod == "PATCH")
        #expect(String(decoding: try #require(patch.httpBody), as: UTF8.self) == #"{"skeins":5}"#)
    }

    @Test func refusesToSaveAnEmptyLabel() async {
        let stub = StubTransport()
        let s = scanner()
        s.enterManually()
        await s.save(api: stub.client(token: "t"))
        #expect(s.errorMessage != nil)
        #expect(stub.requests.isEmpty)
    }

    @Test func startOverKeepsTheBin() {
        let s = scanner()
        s.draft.locationID = "bin-a"
        s.draft.brand = "Cascade"
        s.startOver()
        #expect(s.front == nil)
        #expect(s.draft.brand.isEmpty)
        #expect(s.draft.locationID == "bin-a")
        #expect(s.phase == .capturing)
    }
}

/// A small solid image for photo-dependent tests.
enum UITestImage {
    @MainActor static func make() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30)).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        }
    }
}

#if targetEnvironment(simulator)
private let visionWorks = false
#else
private let visionWorks = true
#endif

/// Photos are turned so the label's text reads upright, whichever way the camera guessed.
/// Needs real Vision text recognition, which never answers in the simulator: run on an iPhone.
@MainActor
@Suite(.enabled(if: visionWorks, "Vision text recognition doesn't run in the simulator"), .timeLimit(.minutes(1)))
struct LabelOrientationTests {
    /// A label drawn upright, then stored turned by `orientation`, like a camera that guessed wrong.
    private func label(turned orientation: UIImage.Orientation) throws -> UIImage {
        let upright = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 600)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 900, height: 600))
            let lines = ["MALABRIGO", "Rios Worsted", "210 yds 192 m 100 g", "Lot AB123", "100% Superwash Merino"]
            for (i, line) in lines.enumerated() {
                (line as NSString).draw(at: CGPoint(x: 40, y: 40 + i * 105),
                                        withAttributes: [.font: UIFont.boldSystemFont(ofSize: 64),
                                                         .foregroundColor: UIColor.black])
            }
        }
        let pixels = try #require(LabelPhoto(upright)?.cgImage)
        // Rotate the pixels the opposite way, so displaying them needs `orientation` to look right.
        let baked: UIImage.Orientation = switch orientation {
        case .left: .right
        case .right: .left
        default: orientation
        }
        let wrong = UIImage(cgImage: pixels, scale: 1, orientation: baked)
        return try #require(LabelPhoto(wrong)?.image)
    }

    @Test(arguments: [UIImage.Orientation.down, .left, .right])
    func turnsSidewaysOrUpsideDownTextUpright(_ turn: UIImage.Orientation) async throws {
        let photo = try #require(await LabelPhoto.prepared(try label(turned: turn)))
        let cgImage = try #require(photo.cgImage)
        #expect(cgImage.width == 900 && cgImage.height == 600)
        #expect(await TextOrientation.best(for: cgImage) == .up)
    }

    @Test func leavesUprightTextAlone() async throws {
        let upright = try label(turned: .up)
        #expect(await TextOrientation.best(for: try #require(upright.cgImage)) == .up)
    }

    @Test func leavesPhotosWithoutTextAlone() async throws {
        let plain = try #require(LabelPhoto(UITestImage.make())?.cgImage)
        #expect(await TextOrientation.best(for: plain) == .up)
    }
}
