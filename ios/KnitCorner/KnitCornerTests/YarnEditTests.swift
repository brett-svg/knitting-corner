import Foundation
import SwiftData
import Testing
@testable import KnitCorner

@MainActor
struct FieldPatchTests {
    private func draft() -> LabelDraft {
        var d = LabelDraft()
        d.brand = "Cascade"; d.productLine = "220"; d.colorway = "Sage"; d.fiber = "Wool"
        d.weight = .worsted; d.yardage = "220"; d.skeins = 3; d.locationID = "b1"; d.notes = "For a hat"
        return d
    }

    @Test func noChangesMeansAnEmptyPatch() {
        var edited = draft()
        edited.colorway = "  Sage "  // retyped with stray spaces
        edited.notes = "For a hat\n"
        #expect(edited.patch(from: draft()).isEmpty)
    }

    @Test func sendsOnlyWhatChanged() {
        var edited = draft()
        edited.colorway = "Moss"
        edited.skeins = 4
        let patch = edited.patch(from: draft())
        #expect(patch.fields == ["colorway": .text("Moss"), "skeins": .number(4)])
    }

    @Test func clearedFieldsBecomeNull() {
        var edited = draft()
        edited.yardage = ""
        edited.weight = nil
        edited.locationID = nil
        edited.notes = "   "
        let patch = edited.patch(from: draft())
        #expect(patch["yardage"] == .null)
        #expect(patch["weight_category"] == .null)
        #expect(patch["storage_location_id"] == .null)
        #expect(patch["notes"] == .null)
        #expect(patch.fields.count == 4)
    }

    @Test func encodesNullsExplicitly() throws {
        var patch = FieldPatch()
        patch.set("colorway", .text("Moss"))
        patch.set("yardage", .null)
        patch.set("skeins", .number(2))
        let json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(patch)) as? [String: Any])
        #expect(json["colorway"] as? String == "Moss")
        #expect(json["skeins"] as? Int == 2)
        #expect(json.keys.contains("yardage") && json["yardage"] is NSNull)
    }

    @Test func prefillsFromAStashYarn() {
        let yarn = StashYarn(YarnDTO(
            id: "a", brand: "Cascade", productLine: "220", colorway: "Sage", dyeLot: "L7", fiber: "Wool",
            weight: "Worsted", yardage: 220, meters: 0, skeinGrams: 100, skeins: 3, swatch: "",
            imageUrl: nil, locationId: "b1", locationName: "Bin A", reserved: false, notes: nil,
            addedAtIso: nil, needleSize: "US 7"))
        let d = LabelDraft(yarn)
        #expect(d.weight == .worsted)
        #expect(d.yardage == "220")
        #expect(d.meters == "", "Zero means unknown, so the field starts blank")
        #expect(d.needleSize == "US 7")
        #expect(d.locationID == "b1")
        #expect(d.notes == "")
    }
}

@MainActor
struct YarnEditAPITests {
    @Test func updateSendsAPatchWithOnlyTheChangedKeys() async throws {
        let stub = StubTransport(["/api/yarns/y1": .init(status: 200, json: #"{"ok":true}"#)])
        var patch = FieldPatch()
        patch.set("colorway", .text("Moss"))
        try await stub.client(token: "t").updateYarn(id: "y1", patch)

        let request = try #require(stub.requests.first)
        #expect(request.httpMethod == "PATCH")
        let body = try JSONSerialization.jsonObject(with: try #require(request.httpBody)) as? [String: Any]
        #expect(body?.keys.sorted() == ["colorway"])
    }

    @Test func deleteSendsDelete() async throws {
        let stub = StubTransport(["/api/yarns/y1": .init(status: 200, json: #"{"ok":true}"#)])
        try await stub.client(token: "t").deleteYarn(id: "y1")
        #expect(stub.requests.first?.httpMethod == "DELETE")
    }

    @Test func deleteSurfacesServerErrors() async {
        let stub = StubTransport(["/api/yarns/y1": .error(500, "Database unavailable")])
        await #expect(throws: APIError.server(status: 500, message: "Database unavailable")) {
            try await stub.client(token: "t").deleteYarn(id: "y1")
        }
    }
}

@MainActor
struct StashSyncSingleYarnTests {
    private func dto(_ id: String, colorway: String = "Sage") -> YarnDTO {
        YarnDTO(id: id, brand: "Cascade", productLine: "220", colorway: colorway, dyeLot: "", fiber: "Wool",
                weight: "DK", yardage: 200, meters: 183, skeinGrams: 100, skeins: 2, swatch: "",
                imageUrl: nil, locationId: nil, locationName: nil, reserved: false, notes: nil, addedAtIso: nil)
    }

    @Test func upsertUpdatesInPlaceAndRemoveDeletesOnlyThatYarn() throws {
        let container = try ModelContainer(for: StashYarn.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        try StashSync.apply([dto("a"), dto("b")], to: context)

        try StashSync.upsert(dto("a", colorway: "Moss"), in: context)
        let all = try context.fetch(FetchDescriptor<StashYarn>(sortBy: [SortDescriptor(\.id)]))
        #expect(all.map(\.colorway) == ["Moss", "Sage"])

        try StashSync.remove(id: "a", from: context)
        #expect(try context.fetch(FetchDescriptor<StashYarn>()).map(\.id) == ["b"])
    }
}
