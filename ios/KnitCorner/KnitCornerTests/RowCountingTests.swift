import Foundation
import Synchronization
import Testing
@testable import KnitCorner

@MainActor
struct RowCountingTests {
    /// A fake server: records what was sent, and can be "offline".
    final class Server: Sendable {
        let sent = Mutex<[String: Int]>([:])
        let offline = Mutex(false)
        func send(_ rows: Int, _ id: String) throws {
            if offline.withLock({ $0 }) { throw URLError(.notConnectedToInternet) }
            sent.withLock { $0[id] = rows }
        }
    }

    private func tempFile() -> URL {
        URL.temporaryDirectory.appending(path: "rows-\(UUID().uuidString).json")
    }

    private func project(_ id: String, rows: Int?) -> ProjectDTO {
        let json = #"{"id":"\#(id)","name":"Hat \#(id)","status":"Active","progress":0.1,"yarnIds":[],"hero":"","updatedAt":"2026-12-01","recipient":null,"giftDate":null,"finishedAt":null\#(rows.map { #","rowCount":\#($0)"# } ?? "")}"#
        return try! JSONDecoder().decode(ProjectDTO.self, from: Data(json.utf8))
    }

    @Test func offlineCountsAreKeptAndSentLater() async {
        let server = Server()
        server.offline.withLock { $0 = true }
        let file = tempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let counting = RowCounting(file: file, delay: .zero) { try server.send($0, $1) }

        counting.add(1, to: "p", server: 10)
        counting.add(1, to: "p")
        await counting.sendPending()
        #expect(counting.rows(for: "p", server: 10) == 12)
        #expect(counting.unsentAfterTrying.contains("p"))

        // Closing and reopening the app keeps the unsent count.
        let reopened = RowCounting(file: file, delay: .zero) { try server.send($0, $1) }
        #expect(reopened.saved.pending["p"] == 12)

        server.offline.withLock { $0 = false }
        await reopened.sendPending()
        #expect(server.sent.withLock { $0["p"] } == 12)
        #expect(!reopened.hasUnsent && reopened.unsentAfterTrying.isEmpty)
    }

    @Test func anUnsentCountBeatsTheServersOlderOne() {
        let counting = RowCounting(file: nil, delay: .seconds(60)) { _, _ in }
        counting.set(30, for: "p")
        counting.merge([project("p", rows: 25), project("q", rows: 7)])
        #expect(counting.rows(for: "p", server: 25) == 30)
        // Nothing pending for q: the server (maybe the website) is the truth.
        #expect(counting.rows(for: "q", server: nil) == 7)
        #expect(counting.saved.names["q"] == "Hat q")
    }

    @Test func neverGoesBelowZeroAndRemembersTheCurrentProject() {
        let counting = RowCounting(file: nil, delay: .seconds(60)) { _, _ in }
        counting.select("p", name: "Hat", server: 0)
        #expect(counting.add(-1, to: "p") == 0)
        #expect(counting.currentProject?.id == "p" && counting.currentProject?.name == "Hat")
    }

    @Test func resetForgetsEverything() {
        let file = tempFile()
        let counting = RowCounting(file: file, delay: .seconds(60)) { _, _ in }
        counting.set(3, for: "p")
        counting.reset()
        #expect(counting.saved == RowCounting.Saved())
        #expect(!FileManager.default.fileExists(atPath: file.path()))
    }
}
