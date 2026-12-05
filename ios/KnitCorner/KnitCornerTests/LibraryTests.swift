import Foundation
import Testing
@testable import KnitCorner

@MainActor
struct ProjectTests {
    private func dto(status: ProjectStatus = .active, gift: String? = "2026-12-24") -> ProjectDTO {
        ProjectDTO(id: "p1", name: "Hat", status: status, progress: 0.5, yarnIds: [], hero: "linear-gradient(#A7F3D0 0%,#166534 100%)",
                   updatedAt: "2026-11-20", recipient: "Mom", giftDate: gift, finishedAt: nil,
                   patternId: "pt1", patternName: "Watch Cap", notes: "Medium")
    }

    @Test func decodesOldAndNewServerReplies() throws {
        let old = #"{"id":"p1","name":"Hat","pattern":"—","status":"Paused","progress":0.25,"yarnIds":["y1"],"hero":"linear-gradient(#fff 0%,#000 100%)","updatedAt":"2026-11-20","recipient":null,"giftDate":null,"finishedAt":null}"#
        let project = try JSONDecoder().decode(ProjectDTO.self, from: Data(old.utf8))
        #expect(project.status == .paused)
        #expect(project.patternId == nil && project.notes == nil)
    }

    @Test func groupsByStatusInWorkingOrder() {
        let projects = [dto(status: .completed), dto(status: .planned), dto(status: .active)]
        #expect(ProjectStore.sections(for: projects).map(\.status) == [.active, .planned, .completed])
    }

    @Test func draftPatchSendsOnlyChangesAndClears() {
        let original = ProjectDraft(dto())
        var edited = original
        #expect(edited.patch(from: original).isEmpty)

        edited.name = "  Warm Hat "
        edited.recipient = ""
        edited.hasGiftDate = false
        edited.patternID = nil
        let patch = edited.patch(from: original)
        #expect(patch["name"] == .text("Warm Hat"))
        #expect(patch["recipient"] == .null)
        #expect(patch["giftDate"] == .null)
        #expect(patch["patternId"] == .null)
        #expect(patch.fields.count == 4)
    }

    @Test func giftDateKeepsItsCalendarDay() throws {
        let draft = ProjectDraft(dto(gift: "2026-12-24"))
        #expect(draft.hasGiftDate)
        #expect(DayFormat.string(from: draft.giftDate) == "2026-12-24")
        #expect(draft.patch(from: draft).isEmpty)
    }

    @Test func newProjectNeedsAName() {
        var draft = ProjectDraft()
        #expect(draft.problem != nil)
        draft.name = "Socks"
        #expect(draft.problem == nil)
        #expect(draft.newProject.name == "Socks")
        #expect(draft.newProject.giftDate == nil)
    }
}

@MainActor
struct PatternTests {
    @Test func fillsOnlyBlankFieldsFromThePDF() throws {
        var fields = PatternFields()
        fields.name = "My Name"
        let json = #"{"name":"PDF Name","designer":"Ann","yarn_weight":"DK","required_yardage":1149.6,"gauge":"22 sts"}"#
        fields.fillBlanks(from: try JSONDecoder().decode(ExtractedPattern.self, from: Data(json.utf8)))
        #expect(fields.name == "My Name")
        #expect(fields.designer == "Ann")
        #expect(fields.weight == .dk)
        #expect(fields.requiredYardage == "1150")
    }

    @Test func patchAndFormUseServerKeys() {
        var original = PatternFields()
        original.name = "Cap"
        original.requiredYardage = "200"
        var edited = original
        edited.gauge = "20 sts"
        edited.requiredYardage = ""
        let patch = edited.patch(from: original)
        #expect(patch.fields == ["gauge": .text("20 sts"), "required_yardage": .null])

        let form = Dictionary(uniqueKeysWithValues: original.formValues.map { ($0.0, $0.1) })
        #expect(form["name"] == "Cap")
        #expect(form["required_yardage"] == "200")
    }

    @Test func rejectsANonWebLink() {
        var fields = PatternFields()
        fields.name = "Cap"
        fields.externalURL = "javascript:alert(1)"
        #expect(fields.problem() != nil)
        fields.externalURL = "https://example.com/cap"
        #expect(fields.problem() == nil)
    }

    @Test func yardageFitMatchesTheWebsite() {
        #expect(Yardage.fit(available: 550, required: 500) == .plenty)
        #expect(Yardage.fit(available: 520, required: 500) == .justEnough)
        #expect(Yardage.fit(available: 400, required: 500) == .short(100))
        #expect(Yardage.fit(available: 400, required: nil) == nil)
        #expect(Yardage.text(1260) == "1,260 yds")
    }

    @Test func searchMatchesEveryWord() {
        let p = PatternDTO(id: "1", name: "Harbor Pullover", designer: "Ann", externalUrl: nil, pdfPath: nil,
                           yarnWeight: "DK", requiredYardage: nil, needleSize: nil, notes: nil, cover: "",
                           coverUrl: nil, gauge: nil, sizes: nil, construction: nil, techniques: nil,
                           garmentType: "Sweater", recommendedYarn: nil, createdAt: "2026-11-01")
        #expect(PatternStore.filter([p], search: "dk sweater").count == 1)
        #expect(PatternStore.filter([p], search: "dk hat").isEmpty)
        #expect(p.link == nil)
    }
}

@MainActor
struct ToolAndNetworkTests {
    @Test func formatsToolSizes() {
        #expect(ToolSize.text(us: "US 6", mm: 4) == "US 6 · 4 mm")
        #expect(ToolSize.text(us: nil, mm: 3.25) == "3.25 mm")
        #expect(ToolSize.needles.first { $0.mm == 4 }?.us == "US 6")
    }

    @Test func multipartCarriesFieldsAndFiles() throws {
        var form = MultipartForm()
        form.add("name", " Cap ")
        form.add("designer", "  ")  // blank: left out
        form.addFile("pdf", filename: "p.pdf", contentType: "application/pdf", data: Data("%PDF".utf8))
        #expect(form.fieldNames == ["name", "pdf"])
        let text = try #require(String(data: form.encoded(), encoding: .utf8))
        #expect(text.contains("name=\"name\"\r\n\r\nCap\r\n"))
        #expect(text.contains("filename=\"p.pdf\"\r\nContent-Type: application/pdf"))
        #expect(text.hasSuffix("--\(form.boundary)--\r\n"))
    }

    @Test func queryStringsArentPercentEncodedIntoThePath() async throws {
        let stub = StubTransport(["/api/tools": .init(status: 200, json: #"{"ok":true}"#)])
        try await stub.client(token: "t").deleteTool(.needle, id: "n1")
        let url = try #require(stub.requests.first?.url)
        #expect(url.path() == "/api/tools")
        #expect(url.query() == "kind=needle&id=n1")
    }

    @Test func greetsByTimeOfDay() throws {
        let morning = try #require(Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: .now))
        #expect(HomeView.greeting(for: morning) == "Good Morning")
    }
}

@MainActor
struct HardeningTests {
    @Test func patternFileNamesStayInTheirFolder() {
        #expect(PatternPDFCache.safeName("3f2b-11aa") == "3f2b-11aa")
        #expect(PatternPDFCache.safeName("../../Library/x") == "Libraryx")
        #expect(PatternPDFCache.safeName("/") == "pattern")
        #expect(PatternPDFCache.url(patternID: "../evil").deletingLastPathComponent().lastPathComponent == "PatternPDFs")
    }

    @Test func uploadFilenamesCantBreakTheirHeader() throws {
        var form = MultipartForm()
        form.addFile("pdf", filename: "a\"\r\nX-Evil: 1.pdf", contentType: "application/pdf", data: Data())
        let text = try #require(String(data: form.encoded(), encoding: .utf8))
        #expect(!text.contains("\r\nX-Evil"))
        #expect(text.contains("filename=\"a___X-Evil: 1.pdf\""))
    }
}

@MainActor
struct ReviewFixTests {
    @Test func dayFormatIgnoresTheUsersCalendarSystem() throws {
        let noon = try #require(DayFormat.localDate(from: "2026-12-05"))
        #expect(DayFormat.string(from: noon) == "2026-12-05")
    }

    @Test func choosingAnotherPDFReplacesTheFirstOnesDetails() throws {
        var fields = PatternFields()
        let before = fields
        var a = ExtractedPattern(); a.name = "A"; a.gauge = "20 sts"
        fields.fillBlanks(from: a)
        let after = fields
        fields.notes = "my note"  // typed by hand: kept
        fields.undoFill(before: before, after: after)
        var b = ExtractedPattern(); b.name = "B"
        fields.fillBlanks(from: b)
        #expect(fields.name == "B")
        #expect(fields.gauge == "")
        #expect(fields.notes == "my note")
    }

    @Test func untouchedOldLinkDoesntBlockSaving() {
        var original = PatternFields()
        original.name = "Cap"
        original.externalURL = "ravelry.com/patterns/cap"
        var edited = original
        edited.gauge = "20 sts"
        #expect(edited.problem(since: original) == nil)
        edited.externalURL = "ftp://x"
        #expect(edited.problem(since: original) != nil)
    }

    @Test func finishingFromTheEditSheetFillsProgress() {
        var original = ProjectDraft()
        original.name = "Hat"
        var edited = original
        edited.status = .completed
        let patch = edited.patch(from: original)
        #expect(patch["progress"] == .decimal(1))
        #expect(patch["finishedOn"] != nil)
    }

    @Test func deadlineReturnsResultsAndTimesOut() async throws {
        let value = try await Deadline.run(seconds: 5) { 42 }
        #expect(value == 42)
        await #expect(throws: Deadline.Expired.self) {
            try await Deadline.run(seconds: 0.05) {
                try await Task.sleep(for: .seconds(5))
                return 1
            }
        }
    }

    @Test func deadlineStopsWhenTheCallerIsCancelled() async {
        let task = Task {
            try await Deadline.run(seconds: 30) {
                try await Task.sleep(for: .seconds(30))
                return 1
            }
        }
        task.cancel()
        let result = await task.result
        #expect(throws: CancellationError.self) { try result.get() }
    }
}

@MainActor
struct YarnNameTests {
    @Test func colorwayLeadsLikeTheWebsite() {
        let name = YarnName(brand: "Malabrigo", productLine: "Rios", colorway: "Azul Profundo")
        #expect(name.headline == "Azul Profundo")
        #expect(name.subtitle == "Malabrigo · Rios")
        #expect(name.spoken == "Azul Profundo, Malabrigo Rios")
    }

    @Test func fallsBackWhenPartsAreMissing() {
        let noColorway = YarnName(brand: "Cascade", productLine: "220", colorway: "")
        #expect(noColorway.headline == "Cascade · 220")
        #expect(noColorway.subtitle == "")
        #expect(YarnName(brand: "", productLine: "", colorway: "").headline == "Unnamed yarn")
    }
}

@MainActor
struct PostLaunchTests {
    private func pattern(_ id: String, weight: String?, yards: Int?) -> PatternDTO {
        PatternDTO(id: id, name: id, designer: nil, externalUrl: nil, pdfPath: nil, yarnWeight: weight,
                   requiredYardage: yards, needleSize: nil, notes: nil, cover: "", coverUrl: nil, gauge: nil,
                   sizes: nil, construction: nil, techniques: nil, garmentType: nil, recommendedYarn: nil,
                   createdAt: "2026-12-01")
    }

    @Test func libraryMatchesWeightAndYardageBiggestFirst() {
        let all = [pattern("small", weight: "DK", yards: 200), pattern("big", weight: "DK", yards: 900),
                   pattern("too-big", weight: "DK", yards: 2000), pattern("other", weight: "Lace", yards: 100),
                   pattern("any", weight: nil, yards: nil)]
        let ids = MakeMatch.library(all, weight: .dk, yardsOnHand: 1000).map(\.id)
        #expect(ids == ["big", "small", "any"])
    }

    @Test func savedSuggestionKeepsItsDetails() throws {
        let json = #"{"id":7,"name":"Hat","url":"https://www.ravelry.com/patterns/library/hat","designer":"Ann","photo":null,"yardage":200,"yardageMax":260,"weight":"DK","gauge":"22 sts","needles":["US 6","US 7"],"free":true,"price":null,"currencySymbol":null,"match":"weight"}"#
        let s = try JSONDecoder().decode(SuggestionDTO.self, from: Data(json.utf8))
        #expect(s.yardageText == "200–260 yds")
        #expect(s.priceText == "Free")
        let f = s.asPatternFields
        #expect(f.weight == .dk && f.requiredYardage == "200" && f.needleSize == "US 6, US 7")
        #expect(f.problem() == nil)
    }

    @Test func rowCountDecodesAndDefaults() throws {
        let json = #"{"id":"p","name":"Hat","status":"Active","progress":0.1,"yarnIds":[],"hero":"","updatedAt":"2026-12-01","recipient":null,"giftDate":null,"finishedAt":null,"rowCount":12}"#
        let p = try JSONDecoder().decode(ProjectDTO.self, from: Data(json.utf8))
        #expect(p.rowCount == 12)
    }
}

@MainActor
struct OfflineResponsesTests {
    @Test func projectsComeFromThePhoneWithoutASignal() async throws {
        let folder = URL.temporaryDirectory.appending(path: "offline-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let offline = OfflineResponses(folder: folder)
        let json = #"{"projects":[{"id":"p","name":"Hat","status":"Active","progress":0.1,"yarnIds":[],"hero":"","updatedAt":"2026-12-01","recipient":null,"giftDate":null,"finishedAt":null}]}"#
        let online = StubTransport(["/api/projects": .init(status: 200, json: json)])
        _ = try await online.client(token: "t", offline: offline).projects()

        let api = StubTransport(failWith: .notConnectedToInternet).client(token: "t", offline: offline)
        let projects = try await api.projects()
        #expect(projects.map(\.name) == ["Hat"])
        #expect(api.lastReplyWasSaved)
    }

    @Test func onlyProjectAndPatternReadsAreKept() {
        #expect(OfflineResponses.isKept("api/projects"))
        #expect(OfflineResponses.isKept("api/patterns/abc"))
        #expect(!OfflineResponses.isKept("api/yarns"))
        #expect(!OfflineResponses.isKept("api/projects?x=1"))
        let file = OfflineResponses(folder: URL(filePath: "/c")).file(for: "api/projects/../x")
        #expect(file.deletingLastPathComponent().path() == "/c/" && !file.lastPathComponent.contains(".."))
    }
}
