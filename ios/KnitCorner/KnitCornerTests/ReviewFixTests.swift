import Foundation
import Synchronization
import Testing
@testable import KnitCorner

/// Regression tests for bugs found in the pre-release review (December 2026).
@MainActor
struct BackgroundLaunchAuthTests {
    let user = User(id: "u1", email: "knitter@example.com", mustChangePassword: false)

    @Test func theSavedTokenIsReadyBeforeRestoreRuns() {
        // Siri or the Lock Screen can launch the app with no screen, so restore() never runs.
        let auth = AuthModel(api: StubTransport().client(), tokens: InMemoryTokenStore(token: "saved"), lastUser: .scratch())
        #expect(auth.api.token == "saved")
    }

    @Test func a401BeforeSignInIsFinishedDoesntThrowTheTokenAway() {
        let tokens = InMemoryTokenStore(token: "saved")
        let auth = AuthModel(api: StubTransport().client(), tokens: tokens, lastUser: .scratch())
        auth.handle(APIError.unauthorized(message: "nope"))
        #expect(tokens.token == "saved")
        #expect(auth.phase == .restoring)
    }

    @Test func openingWithNoSignalUsesTheLastAccount() async {
        let last = LastUserStore.scratch()
        last.save(user)
        let offline = StubTransport(failWith: .notConnectedToInternet)
        let auth = AuthModel(api: offline.client(), tokens: InMemoryTokenStore(token: "saved"), lastUser: last)
        await auth.restore()
        #expect(auth.phase == .signedIn(user))
        #expect(auth.isOfflineSession)
    }

    @Test func anExpiredSessionIsntTheSameAsChoosingToSignOut() async {
        let stub = StubTransport(["/api/auth/refresh": .auth(token: "fresh")])
        let auth = AuthModel(api: stub.client(), tokens: InMemoryTokenStore(token: "old"), lastUser: .scratch())
        await auth.restore()
        auth.handle(APIError.unauthorized(message: "expired"))
        #expect(auth.phase == .signedOut && auth.lastSignOutReason == .expired)

        let other = AuthModel(api: StubTransport(["/api/auth/refresh": .auth(token: "fresh")]).client(),
                              tokens: InMemoryTokenStore(token: "old"), lastUser: .scratch())
        await other.restore()
        other.signOut()
        #expect(other.lastSignOutReason == .chose)
    }
}

@MainActor
struct RowCountingReviewTests {
    /// A server whose first reply can be held back, to make sends overlap.
    final class SlowServer: Sendable {
        let sent = Mutex<[Int]>([])
        let status = Mutex<Int?>(nil)
        func send(_ rows: Int) async throws {
            if let status = status.withLock({ $0 }) { throw APIError.server(status: status, message: "x") }
            try? await Task.sleep(for: .milliseconds(rows == 1 ? 150 : 1))
            sent.withLock { $0.append(rows) }
        }
    }

    @Test func aTapDuringASendIsSentAfterIt() async {
        let server = SlowServer()
        let counting = RowCounting(file: nil, delay: .seconds(60)) { rows, _ in try await server.send(rows) }
        counting.set(1, for: "p")
        let first = Task { await counting.sendPending() }
        try? await Task.sleep(for: .milliseconds(30))
        counting.set(2, for: "p")
        await counting.sendPending()  // joins the pass already running
        await first.value
        #expect(server.sent.withLock { $0.last } == 2)
        #expect(!counting.hasUnsent)
    }

    @Test func aDeletedProjectIsForgottenNotRetriedForever() async {
        let server = SlowServer()
        server.status.withLock { $0 = 404 }
        let counting = RowCounting(file: nil, delay: .seconds(60)) { rows, _ in try await server.send(rows) }
        counting.select("p", name: "Hat", server: 3)
        counting.add(1, to: "p")
        await counting.sendPending()
        #expect(!counting.hasUnsent)
        #expect(counting.currentProject == nil)
    }

    private func project(_ id: String, rows: Int) throws -> ProjectDTO {
        let json = #"{"id":"\#(id)","name":"Hat","status":"Active","progress":0.1,"yarnIds":[],"hero":"","updatedAt":"2026-12-01","recipient":null,"giftDate":null,"finishedAt":null,"rowCount":\#(rows)}"#
        return try JSONDecoder().decode(ProjectDTO.self, from: Data(json.utf8))
    }

    @Test func aListRequestedBeforeTheLastSendDoesntRollTheCountBack() async throws {
        let counting = RowCounting(file: nil, delay: .seconds(60)) { _, _ in }
        let requested = Date.now
        counting.set(20, for: "p")
        await counting.sendPending()
        counting.merge([try project("p", rows: 5)], fetchedAt: requested, isComplete: true)
        #expect(counting.rows(for: "p", server: nil) == 20)
    }

    @Test func projectsMissingFromAFullListAreForgotten() throws {
        let counting = RowCounting(file: nil, delay: .seconds(60)) { _, _ in }
        counting.select("gone", name: "Old", server: 4)
        counting.merge([try project("p", rows: 1)], isComplete: true)
        #expect(counting.saved.names["gone"] == nil && counting.currentProject == nil)
    }

    @Test func openingTheCounterShowsTheServersCountWhenNothingIsUnsent() {
        let counting = RowCounting(file: nil, delay: .seconds(60)) { _, _ in }
        counting.select("p", name: "Hat", server: 50)
        counting.select("p", name: "Hat", server: 80)  // counted on the website meanwhile
        #expect(counting.rows(for: "p", server: nil) == 80)
    }
}

struct BatchItemUpdateTests {
    @Test func clearedFieldsAndNoBinAreSentAsNull() throws {
        let update = BatchItemUpdate(label: YarnLabel(brand: "Malabrigo"), status: "accepted",
                                     locationId: nil, setsLocation: true, notes: "")
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(update)) as? [String: Any]
        let label = json?["label"] as? [String: Any]
        #expect(label?["dye_lot"] is NSNull)
        #expect(label?["brand"] as? String == "Malabrigo")
        #expect(json?["locationId"] is NSNull)
        #expect(json?["notes"] as? String == "")
        #expect(json?["skeins"] == nil)  // not set: not sent
    }
}
