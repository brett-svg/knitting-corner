import Foundation
import Testing
@testable import KnitCorner

@MainActor
struct AuthModelTests {
    let user = User(id: "u1", email: "knitter@example.com", mustChangePassword: false)

    @Test func withNoSavedTokenStartsSignedOut() async {
        let stub = StubTransport()
        let auth = AuthModel(api: stub.client(), tokens: InMemoryTokenStore(), lastUser: .scratch())
        await auth.restore()

        #expect(auth.phase == .signedOut)
        #expect(stub.requests.isEmpty)
    }

    @Test func restoreRefreshesTheSavedToken() async {
        let stub = StubTransport(["/api/auth/refresh": .auth(token: "fresh")])
        let tokens = InMemoryTokenStore(token: "old")
        let auth = AuthModel(api: stub.client(), tokens: tokens, lastUser: .scratch())
        await auth.restore()

        #expect(auth.phase == .signedIn(user))
        #expect(tokens.token == "fresh")
        #expect(auth.api.token == "fresh")
        #expect(stub.requests.first?.value(forHTTPHeaderField: "Authorization") == "Bearer old")
    }

    @Test func restoreRunsOnlyOnce() async {
        let stub = StubTransport(["/api/auth/refresh": .auth(token: "fresh")])
        let auth = AuthModel(api: stub.client(), tokens: InMemoryTokenStore(token: "old"), lastUser: .scratch())
        await auth.restore()
        await auth.restore()
        await auth.restore()

        #expect(auth.phase == .signedIn(user))
        #expect(stub.requests.count == 1)
    }

    @Test func retryAfterBeingOfflineRefreshesAgain() async {
        let offline = StubTransport(failWith: .notConnectedToInternet)
        let tokens = InMemoryTokenStore(token: "saved")
        let auth = AuthModel(api: offline.client(), tokens: tokens, lastUser: .scratch())
        await auth.restore()
        guard case .unreachable = auth.phase else {
            Issue.record("Expected .unreachable, got \(auth.phase)")
            return
        }
        // Still offline: a retry is allowed (it isn't blocked by the run-once guard).
        await auth.restore()
        #expect(offline.requests.count == 2)
    }

    @Test func restoreWithARejectedTokenSignsOut() async {
        let stub = StubTransport(["/api/auth/refresh": .error(401, "Not signed in")])
        let tokens = InMemoryTokenStore(token: "expired")
        let auth = AuthModel(api: stub.client(), tokens: tokens, lastUser: .scratch())
        await auth.restore()

        #expect(auth.phase == .signedOut)
        #expect(tokens.token == nil)
    }

    @Test func restoreWhileOfflineKeepsTheToken() async {
        let stub = StubTransport(failWith: .notConnectedToInternet)
        let tokens = InMemoryTokenStore(token: "saved")
        let auth = AuthModel(api: stub.client(), tokens: tokens, lastUser: .scratch())
        await auth.restore()

        guard case .unreachable = auth.phase else {
            Issue.record("Expected .unreachable, got \(auth.phase)")
            return
        }
        #expect(tokens.token == "saved")
    }

    @Test func signInSavesTheToken() async throws {
        let stub = StubTransport(["/api/auth/signin": .auth(token: "t1")])
        let tokens = InMemoryTokenStore()
        let auth = AuthModel(api: stub.client(), tokens: tokens, lastUser: .scratch())
        try await auth.signIn(email: "knitter@example.com", password: "pw")

        #expect(auth.phase == .signedIn(user))
        #expect(tokens.token == "t1")
    }

    @Test func failedSignInLeavesYouSignedOut() async {
        let stub = StubTransport(["/api/auth/signin": .error(401, "Email or password is incorrect.")])
        let tokens = InMemoryTokenStore()
        let auth = AuthModel(api: stub.client(), tokens: tokens, lastUser: .scratch())
        await auth.restore()
        await #expect(throws: APIError.unauthorized(message: "Email or password is incorrect.")) {
            try await auth.signIn(email: "knitter@example.com", password: "wrong")
        }
        #expect(auth.phase == .signedOut)
        #expect(tokens.token == nil)
    }

    @Test func temporaryPasswordMustBeChangedFirst() async throws {
        let stub = StubTransport([
            "/api/auth/signin": .auth(token: "temp", mustChange: true),
            "/api/auth/change-password": .init(status: 200, json: #"{"ok":true,"token":"real"}"#),
        ])
        let tokens = InMemoryTokenStore()
        let auth = AuthModel(api: stub.client(), tokens: tokens, lastUser: .scratch())
        try await auth.signIn(email: "knitter@example.com", password: "temp-pw")

        var flagged = user
        flagged.mustChangePassword = true
        #expect(auth.phase == .mustChangePassword(flagged))

        try await auth.changePassword(current: "temp-pw", new: "a-new-password")
        #expect(auth.phase == .signedIn(user))
        #expect(tokens.token == "real")
        #expect(stub.requests.last?.value(forHTTPHeaderField: "Authorization") == "Bearer temp")
    }

    @Test func signOutForgetsTheToken() async throws {
        let stub = StubTransport(["/api/auth/signin": .auth(token: "t1")])
        let tokens = InMemoryTokenStore()
        let auth = AuthModel(api: stub.client(), tokens: tokens, lastUser: .scratch())
        try await auth.signIn(email: "knitter@example.com", password: "pw")
        auth.signOut()

        #expect(auth.phase == .signedOut)
        #expect(tokens.token == nil)
        #expect(auth.api.token == nil)
    }

    @Test func aRejectedRequestElsewhereSignsOut() async throws {
        let stub = StubTransport(["/api/auth/signin": .auth(token: "t1")])
        let auth = AuthModel(api: stub.client(), tokens: InMemoryTokenStore(), lastUser: .scratch())
        try await auth.signIn(email: "knitter@example.com", password: "pw")
        auth.handle(APIError.unauthorized(message: "Not signed in"))

        #expect(auth.phase == .signedOut)
    }
}

extension LastUserStore {
    /// A throwaway store, so tests never touch the real app's saved account.
    static func scratch() -> LastUserStore {
        LastUserStore(defaults: UserDefaults(suiteName: "tests-\(UUID().uuidString)")!)
    }
}
