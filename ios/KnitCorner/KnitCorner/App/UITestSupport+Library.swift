#if DEBUG
import CoreGraphics
import Foundation
import Synchronization

/// The `-uiTestSignedIn` fake server's projects, patterns, tools and bins. Like the stash, it keeps
/// changes for the run, so screens behave as they would against the real backend.
extension UITestSupport {
    private nonisolated struct Library: Sendable {
        var projects: [ProjectDTO]
        var patterns: [PatternDTO]
        var needles: [NeedleDTO]
        var hooks: [HookDTO]
        var notions: [NotionDTO]
        var bins: [StorageLocationDTO]
        var nextID = 100

        mutating func newID(_ prefix: String) -> String {
            nextID += 1
            return "\(prefix)\(nextID)"
        }
    }

    private nonisolated static let library = Mutex(Library(
        projects: [
            project("p1", "Featherweight Cardigan", .active, 0.6, yarn: ["y1"], pattern: ("pt1", "Featherweight"),
                    hero: "#FFE4E6,#FDBA74,#C084FC"),
            project("p2", "Sage Hat", .active, 0.25, yarn: ["y4"], pattern: nil, hero: "#A7F3D0,#5EEAD4,#60A5FA",
                    recipient: "Mom", gift: "2026-12-24"),
            project("p3", "Lace Shawl", .planned, 0, yarn: [], pattern: ("pt2", "Stillwater Shawl"),
                    hero: "#E9D5FF,#A78BFA,#60A5FA"),
            project("p4", "Cozy Socks", .completed, 1, yarn: [], pattern: nil, hero: "#FDBA74,#FB7185,#9F1239",
                    finished: "2026-10-02"),
        ],
        patterns: [
            pattern("pt1", "Featherweight", designer: "Mara Lindqvist", weight: "Fingering", yards: 800,
                    garment: "Cardigan", pdf: true, cover: "#FFE4E6,#FDBA74,#C084FC"),
            pattern("pt2", "Stillwater Shawl", designer: "Anna Knits", weight: "Lace", yards: 220,
                    garment: "Shawl", pdf: false, cover: "#E9D5FF,#A78BFA,#60A5FA"),
            pattern("pt3", "Worsted Watch Cap", designer: nil, weight: "Worsted", yards: 200,
                    garment: "Hat", pdf: true, cover: "#A7F3D0,#5EEAD4,#166534"),
        ],
        needles: [
            NeedleDTO(id: "n1", sizeUs: "US 4", sizeMm: 3.5, type: "circular", lengthCm: 80, material: "Nickel", quantity: 1),
            NeedleDTO(id: "n2", sizeUs: "US 6", sizeMm: 4, type: "circular", lengthCm: 40, material: "Wood", quantity: 2),
            NeedleDTO(id: "n3", sizeUs: "US 1", sizeMm: 2.25, type: "dpn", lengthCm: 15, material: "Bamboo", quantity: 5),
        ],
        hooks: [HookDTO(id: "h1", sizeUs: "G/6", sizeMm: 4, material: "Aluminum", quantity: 1)],
        notions: [NotionDTO(id: "no1", name: "Stitch markers", quantity: 30),
                  NotionDTO(id: "no2", name: "Cable needle", quantity: 2)],
        bins: [StorageLocationDTO(id: "b1", name: "Bin A"), StorageLocationDTO(id: "b2", name: "Closet shelf")]
    ))

    private nonisolated static func project(
        _ id: String, _ name: String, _ status: ProjectStatus, _ progress: Double, yarn: [String],
        pattern: (String, String)?, hero: String, recipient: String? = nil, gift: String? = nil, finished: String? = nil
    ) -> ProjectDTO {
        ProjectDTO(id: id, name: name, status: status, progress: progress, yarnIds: yarn,
                   hero: gradient(hero), updatedAt: "2026-11-20", recipient: recipient, giftDate: gift,
                   finishedAt: finished, patternId: pattern?.0, patternName: pattern?.1,
                   patternYardage: id == "p1" ? 800 : nil,
                   notes: id == "p1" ? "Knitting the medium. Sleeves are a bit long; take out an inch." : nil)
    }

    private nonisolated static func pattern(
        _ id: String, _ name: String, designer: String?, weight: String, yards: Int, garment: String,
        pdf: Bool, cover: String
    ) -> PatternDTO {
        PatternDTO(id: id, name: name, designer: designer, externalUrl: "https://example.com/patterns/\(id)",
                   pdfPath: pdf ? "pattern-pdfs/\(id).pdf" : nil, pdfUrl: pdf ? "/api/files/\(id).pdf" : nil,
                   yarnWeight: weight, requiredYardage: yards, needleSize: "US 6 (4 mm)", notes: nil,
                   cover: gradient(cover), coverUrl: nil, gauge: "22 sts × 30 rows = 4 in", sizes: "S, M, L",
                   construction: "Top-down, seamless", techniques: "Raglan increases", garmentType: garment,
                   recommendedYarn: nil, createdAt: "2026-11-01")
    }

    private nonisolated static func gradient(_ hexes: String) -> String {
        let stops = hexes.split(separator: ",").enumerated().map { "\($0.element) \($0.offset * 50)%" }
        return "linear-gradient(135deg,\(stops.joined(separator: ",")))"
    }

    // MARK: Routing

    /// Replies for the library endpoints, or nil for any other request.
    nonisolated static func libraryReply(to request: URLRequest, path: String) -> (status: Int, body: Data)? {
        let method = request.httpMethod ?? "GET"
        let body = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        let parts = path.split(separator: "/").map(String.init)  // ["api", "projects", id, "yarns"]
        guard parts.count >= 2, parts[0] == "api" else { return nil }
        let query = URLComponents(url: request.url ?? URL(filePath: "/"), resolvingAgainstBaseURL: false)?
            .queryItems?.reduce(into: [String: String]()) { $0[$1.name] = $1.value } ?? [:]

        switch parts[1] {
        case "projects": return projectsReply(method, parts, body, query)
        case "patterns": return patternsReply(method, parts, body, request.httpBody)
        case "tools": return toolsReply(method, body, query)
        case "locations": return binsReply(method, parts, body)
        case "labels": return (200, samplePDF(pages: 1))
        case "files" where path.hasSuffix(".pdf"): return (200, samplePDF(pages: 3))
        default: return nil
        }
    }

    private nonisolated static let ok = (200, Data(#"{"ok":true}"#.utf8))
    private nonisolated static let notFound = (404, Data(#"{"error":"Not found"}"#.utf8))

    private nonisolated static func json(_ value: some Encodable) -> (Int, Data) {
        (try? JSONEncoder().encode(value)).map { (200, $0) } ?? notFound
    }

    private nonisolated static func projectsReply(
        _ method: String, _ parts: [String], _ body: [String: Any], _ query: [String: String]
    ) -> (Int, Data) {
        struct List: Encodable { let projects: [ProjectDTO] }
        struct Detail: Encodable { let project: ProjectDTO; let yarns: [YarnDTO] }
        struct Created: Encodable { let ok = true; let id: String }

        if parts.count == 2 {
            if method == "POST" {
                let id = library.withLock { lib -> String in
                    let id = lib.newID("p")
                    let patternID = body["patternId"] as? String
                    lib.projects.insert(ProjectDTO(
                        id: id, name: body["name"] as? String ?? "Untitled",
                        status: ProjectStatus(rawValue: body["status"] as? String ?? "") ?? .planned,
                        progress: 0, yarnIds: [], hero: gradient("#FFE4E6,#FBCFE8,#C084FC"), updatedAt: "2026-11-29",
                        recipient: body["recipient"] as? String, giftDate: body["giftDate"] as? String, finishedAt: nil,
                        patternId: patternID, patternName: lib.patterns.first { $0.id == patternID }?.name,
                        notes: body["notes"] as? String), at: 0)
                    return id
                }
                return json(Created(id: id))
            }
            return json(List(projects: library.withLock { $0.projects }))
        }

        let id = parts[2]
        if parts.count == 4, parts[3] == "yarns" {
            let yarnID = method == "POST" ? body["yarnId"] as? String : query["yarnId"]
            guard let yarnID else { return notFound }
            library.withLock { lib in
                guard let i = lib.projects.firstIndex(where: { $0.id == id }) else { return }
                var ids = lib.projects[i].yarnIds.filter { $0 != yarnID }
                if method == "POST" { ids.append(yarnID) }
                lib.projects[i] = lib.projects[i].with(yarnIds: ids)
            }
            return ok
        }
        switch method {
        case "PATCH":
            library.withLock { lib in
                guard let i = lib.projects.firstIndex(where: { $0.id == id }) else { return }
                let patternName = (body["patternId"] as? String).flatMap { pid in lib.patterns.first { $0.id == pid }?.name }
                lib.projects[i] = lib.projects[i].applying(body, patternName: patternName)
            }
            return ok
        case "DELETE":
            library.withLock { $0.projects.removeAll { $0.id == id } }
            return ok
        default:
            guard let project = library.withLock({ $0.projects.first { $0.id == id } }) else { return notFound }
            let yarns = stash.withLock { all in all.filter { project.yarnIds.contains($0.id) } }
            return json(Detail(project: project, yarns: yarns))
        }
    }

    private nonisolated static func patternsReply(
        _ method: String, _ parts: [String], _ body: [String: Any], _ raw: Data?
    ) -> (Int, Data) {
        struct List: Encodable { let patterns: [PatternDTO] }
        struct One: Encodable { let pattern: PatternDTO }
        struct Created: Encodable { let ok = true; let id: String }

        if parts.count == 3, parts[2] == "extract-from-pdf" {
            return (200, Data("""
                {"extracted":{"name":"Harbor Pullover","designer":"Sample Designer","yarn_weight":"DK",
                "required_yardage":1150,"needle_size":"US 6 (4 mm)","gauge":"22 sts = 4 in","sizes":"XS–3X",
                "construction":"Bottom-up","techniques":"Cables","garment_type":"Sweater",
                "recommended_yarn":null,"notes":null}}
                """.utf8))
        }
        if parts.count == 2 {
            if method == "POST" {
                // Multipart: pull the name field out of the form.
                let text = raw.flatMap { String(data: $0, encoding: .isoLatin1) } ?? ""
                let name = text.components(separatedBy: "name=\"name\"\r\n\r\n").dropFirst().first?
                    .components(separatedBy: "\r\n").first ?? "New pattern"
                let id = library.withLock { lib -> String in
                    let id = lib.newID("pt")
                    lib.patterns.insert(pattern(id, name, designer: nil, weight: "DK", yards: 0, garment: "",
                                                pdf: text.contains("name=\"pdf\""), cover: "#FDE68A,#F59E0B,#92400E"), at: 0)
                    return id
                }
                return json(Created(id: id))
            }
            return json(List(patterns: library.withLock { $0.patterns }))
        }
        let id = parts[2]
        switch method {
        case "PATCH":
            library.withLock { lib in
                guard let i = lib.patterns.firstIndex(where: { $0.id == id }) else { return }
                lib.patterns[i] = lib.patterns[i].applying(body)
            }
            return ok
        case "DELETE":
            library.withLock { $0.patterns.removeAll { $0.id == id } }
            return ok
        default:
            guard let found = library.withLock({ $0.patterns.first { $0.id == id } }) else { return notFound }
            return json(One(pattern: found))
        }
    }

    private nonisolated static func toolsReply(
        _ method: String, _ body: [String: Any], _ query: [String: String]
    ) -> (Int, Data) {
        struct All: Encodable { let needles: [NeedleDTO]; let hooks: [HookDTO]; let notions: [NotionDTO] }
        switch method {
        case "POST":
            library.withLock { lib in
                let quantity = body["quantity"] as? Int ?? 1
                switch body["kind"] as? String {
                case "needle":
                    lib.needles.append(NeedleDTO(id: lib.newID("n"), sizeUs: body["sizeUs"] as? String,
                                                 sizeMm: body["sizeMm"] as? Double, type: body["type"] as? String,
                                                 lengthCm: body["lengthCm"] as? Int, material: body["material"] as? String,
                                                 quantity: quantity))
                case "hook":
                    lib.hooks.append(HookDTO(id: lib.newID("h"), sizeUs: body["sizeUs"] as? String,
                                             sizeMm: body["sizeMm"] as? Double, material: body["material"] as? String,
                                             quantity: quantity))
                default:
                    lib.notions.append(NotionDTO(id: lib.newID("no"), name: body["name"] as? String ?? "", quantity: quantity))
                }
            }
            return ok
        case "PATCH":
            guard let id = body["id"] as? String, let q = body["quantity"] as? Int else { return notFound }
            library.withLock { lib in
                lib.needles = lib.needles.map { $0.id == id ? NeedleDTO(id: $0.id, sizeUs: $0.sizeUs, sizeMm: $0.sizeMm, type: $0.type, lengthCm: $0.lengthCm, material: $0.material, quantity: q) : $0 }
                lib.hooks = lib.hooks.map { $0.id == id ? HookDTO(id: $0.id, sizeUs: $0.sizeUs, sizeMm: $0.sizeMm, material: $0.material, quantity: q) : $0 }
                lib.notions = lib.notions.map { $0.id == id ? NotionDTO(id: $0.id, name: $0.name, quantity: q) : $0 }
            }
            return ok
        case "DELETE":
            guard let id = query["id"] else { return notFound }
            library.withLock { lib in
                lib.needles.removeAll { $0.id == id }
                lib.hooks.removeAll { $0.id == id }
                lib.notions.removeAll { $0.id == id }
            }
            return ok
        default:
            return json(library.withLock { All(needles: $0.needles, hooks: $0.hooks, notions: $0.notions) })
        }
    }

    private nonisolated static func binsReply(_ method: String, _ parts: [String], _ body: [String: Any]) -> (Int, Data) {
        struct Bin: Encodable { let id: String; let name: String; let yarns: [Yarn] }
        struct Yarn: Encodable { let brand, productLine, colorway, weight: String; let skeins: Int }
        struct All: Encodable { let locations: [Bin] }
        struct Created: Encodable { let ok = true; let location: StorageLocationDTO }

        let name = (body["name"] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        if parts.count == 2, method == "POST" {
            let bin = library.withLock { lib -> StorageLocationDTO in
                let bin = StorageLocationDTO(id: lib.newID("b"), name: name)
                lib.bins.append(bin)
                return bin
            }
            return json(Created(location: bin))
        }
        if parts.count == 3 {
            let id = parts[2]
            library.withLock { lib in
                if method == "DELETE" {
                    lib.bins.removeAll { $0.id == id }
                } else if let i = lib.bins.firstIndex(where: { $0.id == id }) {
                    lib.bins[i] = StorageLocationDTO(id: id, name: name)
                }
            }
            return ok
        }
        let yarns = stash.withLock { $0 }
        let bins = library.withLock { $0.bins }.sorted { $0.name < $1.name }.map { bin in
            Bin(id: bin.id, name: bin.name, yarns: yarns.filter { $0.locationId == bin.id }.map {
                Yarn(brand: $0.brand, productLine: $0.productLine, colorway: $0.colorway, weight: $0.weight, skeins: $0.skeins)
            })
        }
        return json(All(locations: bins))
    }

    /// A small PDF of colored blocks, standing in for a pattern or a label sheet.
    nonisolated static func samplePDF(pages: Int) -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let pdf = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        for page in 0..<pages {
            pdf.beginPDFPage(nil)
            pdf.setFillColor(CGColor(red: 0.95, green: 0.92, blue: 0.85, alpha: 1))
            pdf.fill(box)
            for row in 0..<6 {
                let hue = Double((row + page) % 6) / 6
                pdf.setFillColor(CGColor(red: 0.5 + hue / 2, green: 0.4, blue: 0.9 - hue / 2, alpha: 1))
                pdf.fill(CGRect(x: 72, y: 650 - row * 100, width: 468, height: 60))
            }
            pdf.endPDFPage()
        }
        pdf.closePDF()
        return data as Data
    }
}

private extension ProjectDTO {
    nonisolated func with(yarnIds ids: [String]) -> ProjectDTO {
        ProjectDTO(id: id, name: name, status: status, progress: progress, yarnIds: ids, hero: hero,
                   updatedAt: updatedAt, recipient: recipient, giftDate: giftDate, finishedAt: finishedAt,
                   patternId: patternId, patternName: patternName, patternYardage: patternYardage, notes: notes,
                   imageUrl: imageUrl)
    }

    nonisolated func applying(_ f: [String: Any], patternName newPatternName: String?) -> ProjectDTO {
        func text(_ key: String, _ old: String?) -> String? { f.keys.contains(key) ? f[key] as? String : old }
        let newStatus = (f["status"] as? String).flatMap(ProjectStatus.init(rawValue:)) ?? status
        let patternChanged = f.keys.contains("patternId")
        return ProjectDTO(
            id: id, name: text("name", name) ?? name, status: newStatus,
            progress: (f["progress"] as? Double) ?? (f["progress"] as? Int).map(Double.init) ?? progress,
            yarnIds: yarnIds, hero: hero, updatedAt: "2026-11-29", recipient: text("recipient", recipient),
            giftDate: text("giftDate", giftDate),
            finishedAt: newStatus == .completed && status != .completed ? "2026-11-29" : finishedAt,
            patternId: text("patternId", patternId), patternName: patternChanged ? newPatternName : patternName,
            patternYardage: patternChanged ? nil : patternYardage,
            notes: text("notes", notes), imageUrl: imageUrl)
    }
}

private extension PatternDTO {
    nonisolated func applying(_ f: [String: Any]) -> PatternDTO {
        func text(_ key: String, _ old: String?) -> String? { f.keys.contains(key) ? f[key] as? String : old }
        return PatternDTO(
            id: id, name: text("name", name) ?? name, designer: text("designer", designer),
            externalUrl: text("external_url", externalUrl), pdfPath: pdfPath, pdfUrl: pdfUrl,
            yarnWeight: text("yarn_weight", yarnWeight),
            requiredYardage: f.keys.contains("required_yardage") ? f["required_yardage"] as? Int : requiredYardage,
            needleSize: text("needle_size", needleSize), notes: text("notes", notes), cover: cover, coverUrl: coverUrl,
            gauge: text("gauge", gauge), sizes: text("sizes", sizes), construction: text("construction", construction),
            techniques: text("techniques", techniques), garmentType: text("garment_type", garmentType),
            recommendedYarn: text("recommended_yarn", recommendedYarn), createdAt: createdAt)
    }
}
#endif
