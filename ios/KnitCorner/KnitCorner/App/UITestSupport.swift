#if DEBUG
import Foundation
import Synchronization
import SwiftUI

/// Lets UI tests (and screenshots) run the signed-in app without a real account or network.
/// Compiled into debug builds only.
enum UITestSupport {
    static func signedInAuthModel() -> AuthModel {
        // Its own offline cache and saved-account storage: sample data never mixes with a real account's.
        let api = APIClient(baseURL: URL(string: "https://ui-test.invalid")!, transport: fakeServer, offline: nil)
        let lastUser = LastUserStore(defaults: UserDefaults(suiteName: "sample-data") ?? .standard)
        return AuthModel(api: api, tokens: InMemoryTokenStore(token: "ui-test-token"), lastUser: lastUser)
    }

    /// Canned replies keyed by path, shaped like the real backend's.
    /// `nonisolated` so the transport closure, which runs off the main actor, can read it.
    /// Safe because it's an immutable dictionary of strings.
    nonisolated private static let replies: [String: String] = [
        "/api/auth/refresh": """
            {"ok":true,"user":{"id":"ui-test","email":"knitter@example.com","mustChangePassword":false},
             "token":"ui-test-token"}
            """,
        "/api/me": """
            {"user":{"id":"ui-test","email":"knitter@example.com"},
             "stats":{"skeins":42,"yardage":9875,"brands":7,"projects":3}}
            """,
    ]

    // MARK: Stash

    /// The fake stash. Edits and deletes change it for the rest of the run, so a test sees them
    /// survive a refresh. `Mutex` makes it safe to touch from the transport, which runs off the main actor.
    nonisolated static let stash = Mutex<[YarnDTO]>(
        yarns.compactMap { try? JSONDecoder().decode(YarnDTO.self, from: Data($0.utf8)) })
    nonisolated private static let locations = [StorageLocationDTO(id: "b1", name: "Bin A"),
                                                StorageLocationDTO(id: "b2", name: "Closet shelf")]

    /// `GET /api/yarns`, and `GET`/`PATCH`/`DELETE /api/yarns/:id`. Nil for any other request.
    nonisolated private static func stashReply(to request: URLRequest, path: String) -> (status: Int, body: Data)? {
        struct List: Encodable { let yarns: [YarnDTO]; let locations: [StorageLocationDTO] }
        struct Detail: Encodable { let yarn: YarnDTO; let projects: [Project] }
        struct Project: Encodable { let id, name, status: String; let progress: Double }
        let ok = Data(#"{"ok":true}"#.utf8)
        let notFound = Data(#"{"error":"Not found"}"#.utf8)
        let encoder = JSONEncoder()

        if path == "/api/yarns", request.httpMethod == "GET" {
            let body = try? encoder.encode(List(yarns: stash.withLock { $0 }, locations: locations))
            return (200, body ?? notFound)
        }
        let prefix = "/api/yarns/"
        guard path.hasPrefix(prefix) else { return nil }
        if path.hasSuffix("/photo") { return (200, ok) }
        if path == "/api/yarns/move", request.httpMethod == "POST" {
            let body = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            let ids = Set((body["ids"] as? [String]) ?? [])
            let bin = body["locationId"] as? String
            stash.withLock { yarns in
                for i in yarns.indices where ids.contains(yarns[i].id) {
                    yarns[i] = yarns[i].applying(["storage_location_id": bin as Any], locations: locations)
                }
            }
            return (200, Data(#"{"ok":true,"moved":\#(ids.count)}"#.utf8))
        }
        let id = String(path.dropFirst(prefix.count))
        switch request.httpMethod {
        case "PATCH":
            let fields = request.httpBody
                .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            let found = stash.withLock { yarns -> Bool in
                guard let i = yarns.firstIndex(where: { $0.id == id }) else { return false }
                yarns[i] = yarns[i].applying(fields, locations: locations)
                return true
            }
            return found ? (200, ok) : (404, notFound)
        case "DELETE":
            stash.withLock { $0.removeAll { $0.id == id } }
            return (200, ok)
        default:
            guard let yarn = stash.withLock({ $0.first { $0.id == id } }) else { return (404, notFound) }
            let projects = id == "y1"
                ? [Project(id: "p1", name: "Featherweight Cardigan", status: "Active", progress: 0.6)] : []
            return (200, (try? encoder.encode(Detail(yarn: yarn, projects: projects))) ?? notFound)
        }
    }

    /// Replies to POSTs (adding yarn), keyed by path.
    nonisolated private static let postReplies: [String: String] = [
        "/api/ravelry/resolve": """
            {"label":{"brand":"Malabrigo Yarn","product_line":"Rios","fiber":"100% Superwash Merino Wool",
             "weight_category":"Worsted","yardage":210,"meters":192,"skein_weight_grams":100,
             "colorway":"Azul Profundo","dye_lot":"AB123","needle_size":null,"swatch_hex":"#1E3A8A"},
             "ravelry":{"yarn":{"id":42,"name":"Rios","company":"Malabrigo Yarn"},"matchedBy":"auto",
             "candidates":[],"overrides":["brand","fiber","skein_weight_grams"]}}
            """,
        "/api/yarns": #"{"ok":true,"persisted":true,"id":"new-yarn","imageUrl":null}"#,
    ]

    /// Pretends to read a label on-device. The colorway isn't in its "recognized text",
    /// so the review form should flag it for checking.
    struct FakeLabelReader: LabelReader {
        var isAvailable: Bool { true }
        func read(_ photos: [CGImage]) async throws -> LabelReading {
            try await Task.sleep(for: .milliseconds(300))
            return LabelReading(
                label: YarnLabel(brand: "Malabrigo", productLine: "Rios", fiber: "Merino",
                                 weightCategory: "Worsted", yardage: 210, meters: 192,
                                 skeinWeightGrams: 100, colorway: "Azul Profundo", dyeLot: "AB123"),
                recognizedText: "MALABRIGO Rios Merino Worsted 210 yds 192 m 100 g Lot AB123"
            )
        }
    }

    /// A drawn stand-in for a label photo.
    static func sampleLabelPhoto() -> LabelPhoto? {
        let renderer = ImageRenderer(content:
            VStack(spacing: 8) {
                Text("MALABRIGO").font(.system(size: 40, weight: .black))
                Text("Rios · Worsted").font(.system(size: 28))
                Text("210 yds / 192 m · 100 g").font(.system(size: 22))
                Text("Lot AB123").font(.system(size: 22))
            }
            .foregroundStyle(.black)
            .frame(width: 600, height: 400)
            .background(Color(red: 0.95, green: 0.92, blue: 0.85))
        )
        return renderer.uiImage.flatMap(LabelPhoto.init)
    }

    /// Sample stash: a spread of weights, colors, bins and one reserved skein.
    nonisolated private static let yarns: [String] = [
        yarn("y1", "Malabrigo", "Rios", "Azul Profundo", "Worsted", 210, 3, "#BFDBFE,#3B82F6,#1E3A8A", bin: "Bin A", reserved: true),
        yarn("y2", "Madelinetosh", "Tosh Merino Light", "Ginger", "Fingering", 420, 2, "#FDE68A,#F59E0B,#92400E", bin: "Bin A"),
        yarn("y3", "Lion Brand", "Wool-Ease", "Fisherman", "Worsted", 197, 4, "#FFFBEB,#FEF3C7,#D6BB7E", bin: nil),
        yarn("y4", "Cascade", "220", "Sage", "Worsted", 220, 5, "#A7F3D0,#5EEAD4,#166534", bin: "Closet shelf"),
        yarn("y5", "Drops", "Kid-Silk", "Light Pink", "Lace", 230, 1, "#FFE4E6,#F472B6,#9F1239", bin: "Closet shelf"),
        yarn("y6", "Berroco", "Ultra Alpaca", "Charcoal", "Aran", 215, 2, "#F3F4F6,#9CA3AF,#374151", bin: nil),
    ]

    nonisolated private static func yarn(
        _ id: String, _ brand: String, _ line: String, _ colorway: String, _ weight: String,
        _ yardage: Int, _ skeins: Int, _ hexes: String, bin: String?, reserved: Bool = false
    ) -> String {
        let stops = hexes.split(separator: ",").enumerated()
            .map { "\($0.element) \($0.offset * 50)%" }.joined(separator: ",")
        let binID = bin == "Bin A" ? "b1" : "b2"
        let location = bin.map { #""locationId":"\#(binID)","locationName":"\#($0)""# }
            ?? #""locationId":null,"locationName":null"#
        return """
            {"id":"\(id)","brand":"\(brand)","productLine":"\(line)","colorway":"\(colorway)",\
            "dyeLot":"","fiber":"Merino wool","weight":"\(weight)","yardage":\(yardage),\
            "meters":\(yardage * 9 / 10),"skeinGrams":100,"skeins":\(skeins),\
            "swatch":"linear-gradient(135deg,\(stops))","imageUrl":null,\(location),\
            "reserved":\(reserved),"notes":null,"addedAtIso":"2026-11-0\(id.dropFirst())T12:00:00.000Z"}
            """
    }

    private static let fakeServer: APIClient.Transport = { request in
        let path = request.url?.path() ?? ""
        if let (status, body) = stashReply(to: request, path: path) ?? libraryReply(to: request, path: path) {
            guard let url = request.url,
                  let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)
            else { throw URLError(.badURL) }
            return (body, response)
        }
        if request.httpMethod == "POST", let reply = postReplies[path] {
            guard let url = request.url,
                  let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
            else { throw URLError(.badURL) }
            return (Data(reply.utf8), response)
        }
        // Signing in here would otherwise fail with a confusing error, since this fake server
        // knows no real accounts. Say what's going on instead.
        if path == "/api/auth/signin" || path == "/api/auth/signup" {
            let message = #"{"error":"This copy of the app is running with sample data for testing. Relaunch it normally to sign in."}"#
            guard let url = request.url,
                  let response = HTTPURLResponse(url: url, statusCode: 400, httpVersion: nil, headerFields: nil)
            else { throw URLError(.badURL) }
            return (Data(message.utf8), response)
        }
        let body = replies[path] ?? #"{"error":"Not found"}"#
        let status = replies[path] == nil ? 404 : 200
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)
        else { throw URLError(.badURL) }
        return (Data(body.utf8), response)
    }
}

private extension YarnDTO {
    /// This yarn with a `PATCH /api/yarns/:id` body applied, as the real server would store it.
    nonisolated func applying(_ f: [String: Any], locations: [StorageLocationDTO]) -> YarnDTO {
        func text(_ key: String, _ old: String) -> String { f.keys.contains(key) ? f[key] as? String ?? "" : old }
        func number(_ key: String, _ old: Int) -> Int { f.keys.contains(key) ? f[key] as? Int ?? 0 : old }
        let binID = f.keys.contains("storage_location_id") ? f["storage_location_id"] as? String : locationId
        return YarnDTO(
            id: id, brand: text("brand", brand), productLine: text("product_line", productLine),
            colorway: text("colorway", colorway), dyeLot: text("dye_lot", dyeLot), fiber: text("fiber", fiber),
            weight: text("weight_category", weight), yardage: number("yardage", yardage),
            meters: number("meters", meters), skeinGrams: number("skein_weight_grams", skeinGrams),
            skeins: number("skeins", skeins), swatch: swatch, imageUrl: imageUrl, locationId: binID,
            locationName: locations.first { $0.id == binID }?.name, reserved: reserved,
            notes: f.keys.contains("notes") ? f["notes"] as? String : notes, addedAtIso: addedAtIso,
            needleSize: text("needle_size", needleSize ?? ""))
    }
}
#endif
