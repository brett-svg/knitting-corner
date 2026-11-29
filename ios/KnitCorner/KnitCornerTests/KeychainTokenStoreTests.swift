import Testing
@testable import KnitCorner

/// Runs against the simulator's real Keychain, under a test-only account name.
@MainActor
@Suite(.serialized)
struct KeychainTokenStoreTests {
    let store = KeychainTokenStore(account: "unit-test-token")

    @Test func savesReplacesAndDeletes() throws {
        try store.delete()
        #expect(try store.load() == nil)

        try store.save("first")
        #expect(try store.load() == "first")

        try store.save("second")
        #expect(try store.load() == "second")

        try store.delete()
        #expect(try store.load() == nil)
        try store.delete() // deleting twice is fine
    }
}
