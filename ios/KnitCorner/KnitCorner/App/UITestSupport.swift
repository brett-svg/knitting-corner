#if DEBUG
import Foundation

/// Lets UI tests (and screenshots) run the signed-in app without a real account or network.
/// Compiled into debug builds only.
enum UITestSupport {
    static func signedInAuthModel() -> AuthModel {
        let api = APIClient(baseURL: URL(string: "https://ui-test.invalid")!, transport: fakeServer)
        return AuthModel(api: api, tokens: InMemoryTokenStore(token: "ui-test-token"))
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
        "/api/yarns": #"{"yarns":[\#(yarns.joined(separator: ","))],"locations":[{"id":"b1","name":"Bin A"},{"id":"b2","name":"Closet shelf"}]}"#,
        "/api/yarns/y1": #"{"yarn":\#(yarns[0]),"projects":[{"id":"p1","name":"Featherweight Cardigan","status":"Active","progress":0.6}]}"#,
    ]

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
        let location = bin.map { #""locationId":"loc-\#($0)","locationName":"\#($0)""# }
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
#endif
