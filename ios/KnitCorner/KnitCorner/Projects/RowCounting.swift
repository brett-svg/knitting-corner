import Foundation
import Observation
import os

/// The row counts, kept on the phone first and sent to the server when it can be reached.
///
/// Every way of counting goes through here: the counter screen, the pattern view, Siri, the
/// Action Button, Control Center and the Lock Screen. A tap is saved on the phone at once
/// (so a count survives no signal, or the app being closed) and sent a moment later. Sends that
/// fail stay queued and are retried when the app comes back or the next count is made.
@MainActor
@Observable
final class RowCounting {
    /// Sends one project's count to the server.
    typealias Sender = @MainActor (_ rows: Int, _ projectID: String) async throws -> Void

    /// What's kept on disk between launches.
    struct Saved: Codable, Equatable {
        /// The latest count for each project, as far as this phone knows.
        var counts: [String: Int] = [:]
        /// Counts not yet confirmed by the server.
        var pending: [String: Int] = [:]
        /// Project names, so Siri and the Lock Screen can name a project without the network.
        var names: [String: String] = [:]
        /// The project most recently counted: what "add a row" means with no project named.
        var currentProjectID: String?
    }

    private(set) var saved: Saved
    /// Projects whose last send failed (no signal, server down). Cleared when one gets through.
    private(set) var unsentAfterTrying: Set<String> = []
    /// Called after every change to a count (the Lock Screen activity listens).
    var onChange: (@MainActor (_ projectID: String, _ rows: Int) -> Void)?

    private let file: URL?
    private let send: Sender
    private let delay: Duration
    private var sendTask: Task<Void, Never>?
    private let logger = Logger(subsystem: "com.brettmeadors.KnitCorner", category: "RowCounting")

    /// - Parameters:
    ///   - file: where to keep counts; nil keeps them in memory only (tests, sample data).
    ///   - delay: how long to wait after the last tap before sending.
    init(file: URL?, delay: Duration = .milliseconds(800), send: @escaping Sender) {
        self.file = file
        self.delay = delay
        self.send = send
        saved = file.flatMap { try? JSONDecoder().decode(Saved.self, from: Data(contentsOf: $0)) } ?? Saved()
    }

    static var defaultFile: URL {
        URL.applicationSupportDirectory.appending(path: "RowCounts.json")
    }

    // MARK: Reading

    /// The count to show: this phone's if it has one, otherwise the server's.
    func rows(for projectID: String, server: Int?) -> Int {
        saved.counts[projectID] ?? server ?? 0
    }

    var hasUnsent: Bool { !saved.pending.isEmpty }

    var currentProject: (id: String, name: String)? {
        guard let id = saved.currentProjectID else { return nil }
        return (id, saved.names[id] ?? String(localized: "Your project"))
    }

    // MARK: Learning about projects

    /// Takes in a fresh project list from the server. A count still waiting to be sent wins over
    /// the server's, which is older; otherwise the server's is the truth (it may have changed on
    /// the website). Projects missing from a complete list were deleted, so they're forgotten.
    ///
    /// - Parameter fetchedAt: when the request for this list started. A list requested before the
    ///   last confirmed send may predate it, so its counts are ignored.
    func merge(_ projects: [ProjectDTO], fetchedAt: Date = .now, isComplete: Bool = false) {
        var next = saved
        let countsAreFresh = fetchedAt >= lastConfirmedSend
        var changed: [(String, Int)] = []
        for project in projects {
            next.names[project.id] = project.name
            if countsAreFresh, next.pending[project.id] == nil, let server = project.rowCount,
               next.counts[project.id] != server {
                next.counts[project.id] = server
                changed.append((project.id, server))
            }
        }
        if isComplete {
            let present = Set(projects.map(\.id))
            for id in Set(next.names.keys).union(next.counts.keys).union(next.pending.keys) where !present.contains(id) {
                Self.remove(id, from: &next)
            }
        }
        update(next)
        for (id, rows) in changed { onChange?(id, rows) }
    }

    /// Opening a project's counter makes it the one Siri and Control Center count. The count
    /// shown is the server's unless this phone has one it hasn't sent yet.
    func select(_ projectID: String, name: String, server: Int?) {
        var next = saved
        next.currentProjectID = projectID
        next.names[projectID] = name
        if next.pending[projectID] == nil, let server { next.counts[projectID] = server }
        if next.counts[projectID] == nil { next.counts[projectID] = 0 }
        update(next)
    }

    /// A deleted project: stop counting it and stop trying to send its count.
    func forget(_ projectID: String) {
        var next = saved
        Self.remove(projectID, from: &next)
        unsentAfterTrying.remove(projectID)
        update(next)
    }

    private static func remove(_ id: String, from saved: inout Saved) {
        saved.names[id] = nil
        saved.counts[id] = nil
        saved.pending[id] = nil
        if saved.currentProjectID == id { saved.currentProjectID = nil }
    }

    // MARK: Counting

    /// The server's limit.
    static let maxRows = 100_000

    /// Adds (or with a negative `delta`, takes back) rows; never below 0.
    @discardableResult
    func add(_ delta: Int, to projectID: String, server: Int? = nil) -> Int {
        set(rows(for: projectID, server: server) + delta, for: projectID)
    }

    @discardableResult
    func set(_ rows: Int, for projectID: String) -> Int {
        let value = min(Self.maxRows, max(0, rows))
        var next = saved
        next.counts[projectID] = value
        next.pending[projectID] = value
        update(next)
        onChange?(projectID, value)
        scheduleSend()
        return value
    }

    // MARK: Sending

    /// Thrown by the sender when there's no session yet; the count stays queued.
    struct NotSignedIn: Error {}

    private var isSending = false
    private var needsAnotherPass = false
    /// When a send last succeeded: lists requested before this can't be trusted for counts.
    private var lastConfirmedSend = Date.distantPast

    private func scheduleSend() {
        sendTask?.cancel()
        sendTask = Task { [delay] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await sendPending()
        }
    }

    /// Sends every queued count. One pass at a time: a call while a pass is running asks for
    /// another pass when it finishes, so a tap made mid-send is never left behind.
    func sendPending() async {
        if isSending {
            needsAnotherPass = true
            return
        }
        isSending = true
        defer { isSending = false }
        repeat {
            needsAnotherPass = false
            for (projectID, value) in saved.pending {
                do {
                    try await send(value, projectID)
                    lastConfirmedSend = .now
                    if saved.pending[projectID] == value {
                        var next = saved
                        next.pending[projectID] = nil
                        update(next)
                    } else {
                        needsAnotherPass = true  // a newer tap arrived while this one was sent
                    }
                    unsentAfterTrying.remove(projectID)
                } catch let error as APIError where Self.isPermanent(error) {
                    // The project is gone (or the count was refused): retrying can't help.
                    logger.info("Dropped a row count the server won't take: \(error.localizedDescription, privacy: .public)")
                    if case .server(404, _) = error { forget(projectID) } else {
                        var next = saved
                        next.pending[projectID] = nil
                        update(next)
                        unsentAfterTrying.remove(projectID)
                    }
                } catch {
                    unsentAfterTrying.insert(projectID)
                    logger.info("Row count kept on the phone: \(error.localizedDescription, privacy: .public)")
                }
            }
        } while needsAnotherPass && !saved.pending.isEmpty
    }

    /// Like sendPending, but gives up waiting after `limit` (the count stays queued). For Siri
    /// and the Lock Screen, which only allow a short time.
    func sendPending(within limit: Duration) async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.sendPending() }
            group.addTask { try? await Task.sleep(for: limit) }
            await group.next()
            group.cancelAll()
        }
    }

    private static func isPermanent(_ error: APIError) -> Bool {
        if case .server(let status, _) = error { return status == 404 || status == 400 }
        return false
    }

    /// Forgets everything (sign-out).
    func reset() {
        sendTask?.cancel()
        unsentAfterTrying = []
        update(Saved())
        if let file { try? FileManager.default.removeItem(at: file) }
    }

    private func update(_ next: Saved) {
        guard next != saved else { return }
        saved = next
        guard let file else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            logger.error("Couldn't save row counts: \(error.localizedDescription, privacy: .public)")
        }
    }
}
