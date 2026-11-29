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
    ]

    private static let fakeServer: APIClient.Transport = { request in
        let path = request.url?.path() ?? ""
        let body = replies[path] ?? #"{"error":"Not found"}"#
        let status = replies[path] == nil ? 404 : 200
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)
        else { throw URLError(.badURL) }
        return (Data(body.utf8), response)
    }
}
#endif
