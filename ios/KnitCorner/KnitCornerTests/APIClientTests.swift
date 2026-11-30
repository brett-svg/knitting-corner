import Foundation
import Testing
@testable import KnitCorner

@MainActor
struct APIClientTests {
    @Test func signInSendsCredentialsAndAsksForAToken() async throws {
        let stub = StubTransport(["/api/auth/signin": .auth(token: "t1")])
        let response = try await stub.client().signIn(email: "knitter@example.com", password: "secret")

        #expect(response.token == "t1")
        #expect(response.user.email == "knitter@example.com")
        let request = try #require(stub.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        let body = try JSONSerialization.jsonObject(with: try #require(request.httpBody)) as? [String: Any]
        #expect(body?["email"] as? String == "knitter@example.com")
        #expect(body?["password"] as? String == "secret")
        #expect(body?["token"] as? Bool == true)
    }

    @Test func attachesTheBearerToken() async throws {
        let stub = StubTransport(["/api/me": .init(status: 200, json: """
            {"user":{"id":"u1","email":"knitter@example.com"},
             "stats":{"skeins":12,"yardage":2400.5,"brands":3,"projects":1}}
            """)])
        let me = try await stub.client(token: "abc").me()

        #expect(me.stats == StashStats(skeins: 12, yardage: 2400.5, brands: 3, projects: 1))
        #expect(stub.requests.first?.value(forHTTPHeaderField: "Authorization") == "Bearer abc")
    }

    @Test func signUpSendsTheInviteCodeOnlyWhenGiven() async throws {
        let stub = StubTransport(["/api/auth/signup": .auth(token: "t1")])
        _ = try await stub.client().signUp(email: "a@b.c", password: "password123", invite: "ABCD-EFGH")
        _ = try await stub.client().signUp(email: "a@b.c", password: "password123")

        let bodies = try stub.requests.map {
            try JSONSerialization.jsonObject(with: try #require($0.httpBody)) as? [String: Any]
        }
        #expect(bodies.first??["invite"] as? String == "ABCD-EFGH")
        #expect(bodies.last??.keys.contains("invite") == false)
    }

        @Test func surfacesTheServersErrorMessage() async {
        let stub = StubTransport(["/api/auth/signup": .error(400, "Password must be at least 8 characters.")])
        await #expect(throws: APIError.server(status: 400, message: "Password must be at least 8 characters.")) {
            try await stub.client().signUp(email: "a@b.c", password: "short")
        }
    }

    @Test func mapsUnauthorizedAndPasswordChangeRequired() async {
        let stub = StubTransport([
            "/api/me": .error(403, "Password change required"),
            "/api/auth/refresh": .error(401, "Not signed in"),
        ])
        await #expect(throws: APIError.passwordChangeRequired) { try await stub.client(token: "t").me() }
        await #expect(throws: APIError.unauthorized(message: "Not signed in")) {
            try await stub.client(token: "t").refresh()
        }
    }

    @Test func mapsTransportFailuresToNetworkErrors() async {
        let stub = StubTransport(failWith: .notConnectedToInternet)
        await #expect(throws: APIError.network(.notConnectedToInternet)) { try await stub.client().me() }
    }

    @Test func treatsNonJSONAsInvalidResponse() async {
        let stub = StubTransport(["/api/me": .init(status: 502, json: "<html>Bad Gateway</html>")])
        await #expect(throws: APIError.invalidResponse) { try await stub.client(token: "t").me() }
    }
}
