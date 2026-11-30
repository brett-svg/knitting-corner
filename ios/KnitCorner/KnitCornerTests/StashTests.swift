import Foundation
import SwiftData
import Testing
@testable import KnitCorner

@MainActor
struct SwatchTests {
    @Test func parsesHexStopsFromCSS() {
        let css = "linear-gradient(135deg,#A7F3D0 0%,#5eead4 35%,#166534 100%)"
        #expect(Swatch.hexes(fromCSS: css) == ["A7F3D0", "5EEAD4", "166534"])
        #expect(Swatch.hexes(fromCSS: "none").isEmpty)
    }

    @Test func ordersHuesAroundTheWheelWithGraysLast() {
        let red = Swatch.hue(of: ["FF0000"])
        let green = Swatch.hue(of: ["00FF00"])
        let blue = Swatch.hue(of: ["0000FF"])
        let gray = Swatch.hue(of: ["808080"])
        #expect(red < green && green < blue && blue < gray)
    }
}

@MainActor
struct StashSyncTests {
    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(for: StashYarn.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return ModelContext(container)
    }

    private func dto(_ id: String, weight: String = "DK", colorway: String = "Sage",
                     skeins: Int = 2, reserved: Bool = false, bin: String? = nil) -> YarnDTO {
        YarnDTO(id: id, brand: "Cascade", productLine: "220", colorway: colorway, dyeLot: "",
                fiber: "Wool", weight: weight, yardage: 200, meters: 183, skeinGrams: 100,
                skeins: skeins, swatch: "linear-gradient(#A7F3D0 0%,#166534 100%)", imageUrl: nil,
                locationId: bin, locationName: bin, reserved: reserved, notes: nil,
                addedAtIso: "2026-11-01T12:00:00.000Z")
    }

    @Test func insertsUpdatesAndDeletes() throws {
        let context = try makeContext()
        try StashSync.apply([dto("a"), dto("b")], to: context)
        #expect(try context.fetchCount(FetchDescriptor<StashYarn>()) == 2)

        try StashSync.apply([dto("a", skeins: 7)], to: context)
        let all = try context.fetch(FetchDescriptor<StashYarn>())
        #expect(all.map(\.id) == ["a"])
        #expect(all.first?.skeins == 7)
        #expect(all.first?.totalYardage == 1400)
    }

    @Test func derivesSearchAndSectionFields() throws {
        let context = try makeContext()
        try StashSync.apply([dto("a", weight: "Lace", bin: "Bin A")], to: context)
        let yarn = try #require(try context.fetch(FetchDescriptor<StashYarn>()).first)
        #expect(yarn.weightSection == "0|Lace")
        #expect(SectionTitle.display(yarn.weightSection, grouping: .weight) == "Lace")
        #expect(yarn.locationSection == "Bin A")
        #expect(yarn.searchText.contains("bin a"))
        #expect(yarn.swatchHexes == ["A7F3D0", "166534"])
        #expect(yarn.addedAt == (try Date("2026-11-01T12:00:00.000Z",
                                          strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))))
    }

    @Test func wipeRemovesEverything() throws {
        let context = try makeContext()
        try StashSync.apply([dto("a"), dto("b")], to: context)
        try StashSync.wipe(context)
        #expect(try context.fetchCount(FetchDescriptor<StashYarn>()) == 0)
    }

    @Test func filterPredicateCombinesSearchWeightAndAvailability() throws {
        let context = try makeContext()
        try StashSync.apply([
            dto("dk-sage", weight: "DK", colorway: "Sage"),
            dto("dk-rose", weight: "DK", colorway: "Rose", reserved: true),
            dto("lace-sage", weight: "Lace", colorway: "Sage"),
        ], to: context)

        func ids(_ filter: StashFilter) throws -> Set<String> {
            Set(try context.fetch(FetchDescriptor(predicate: filter.predicate)).map(\.id))
        }

        #expect(try ids(StashFilter()) == ["dk-sage", "dk-rose", "lace-sage"])
        #expect(try ids(StashFilter(search: "  SAGE ")) == ["dk-sage", "lace-sage"])
        #expect(try ids(StashFilter(weight: .dk)) == ["dk-sage", "dk-rose"])
        #expect(try ids(StashFilter(availability: .reserved)) == ["dk-rose"])
        #expect(try ids(StashFilter(search: "sage", weight: .dk, availability: .available)) == ["dk-sage"])
    }

    @Test func decodesTheServersYarnJSON() throws {
        let json = """
            {"yarns":[{"id":"1","brand":"Malabrigo","productLine":"Rios","colorway":"Azul","dyeLot":"",
            "fiber":"Merino","weight":"Worsted","yardage":210,"meters":192,"skeinGrams":100,"skeins":3,
            "storage":"","swatch":"linear-gradient(135deg,#BFDBFE 0%,#1E3A8A 100%)","imageUrl":"/api/files/u/y.jpg",
            "locationId":null,"locationName":null,"reserved":false,"notes":null,"ravelryYarnId":null,
            "addedAt":"2026-11-01","addedAtIso":"2026-11-01T12:00:00.000Z"}],"locations":[]}
            """
        let response = try JSONDecoder().decode(YarnsResponse.self, from: Data(json.utf8))
        #expect(response.yarns.first?.imageUrl == "/api/files/u/y.jpg")
    }
}

@MainActor
struct FileRequestTests {
    @Test func attachesTokenAndPrefersTheCache() throws {
        let api = APIClient(baseURL: URL(string: "https://example.test")!, token: "abc")
        let request = try #require(api.fileRequest(path: "/api/files/u/1/photo.jpg"))
        #expect(request.url?.absoluteString == "https://example.test/api/files/u/1/photo.jpg")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer abc")
        #expect(request.cachePolicy == .returnCacheDataElseLoad)
        #expect(api.fileRequest(path: nil) == nil)
    }

    @Test func pluralizesSkeins() {
        #expect(Plural.skeins(1) == "1 skein")
        #expect(Plural.skeins(3) == "3 skeins")
    }
}

@MainActor
struct AppIconChoiceTests {
    @Test func mapsToAndFromAlternateIconNames() {
        #expect(AppIconChoice.rainbow.alternateIconName == nil)
        #expect(AppIconChoice.gold.alternateIconName == "AppIcon-Gold")
        #expect(AppIconChoice(alternateIconName: nil) == .rainbow)
        #expect(AppIconChoice(alternateIconName: "AppIcon-Lavender") == .lavender)
        #expect(AppIconChoice(alternateIconName: "Unknown") == .rainbow)
    }
}
