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

    /// Takes in what the server says. A count still waiting to be sent wins over the server's,
    /// which is older; otherwise the server's is the truth (it may have changed on the website).
    func merge(_ projects: [ProjectDTO]) {
        var next = saved
        for project in projects {
            next.names[project.id] = project.name
            if next.pending[project.id] == nil, let server = project.rowCount {
                next.counts[project.id] = server
            }
        }
        update(next)
    }

    /// Opening a project's counter makes it the one Siri and Control Center count.
    func select(_ projectID: String, name: String, server: Int?) {
        var next = saved
        next.currentProjectID = projectID
        next.names[projectID] = name
        if next.counts[projectID] == nil { next.counts[projectID] = server ?? 0 }
        update(next)
    }

    // MARK: Counting

    /// Adds (or with a negative `delta`, takes back) rows; never below 0.
    @discardableResult
    func add(_ delta: Int, to projectID: String, server: Int? = nil) -> Int {
        set(rows(for: projectID, server: server) + delta, for: projectID)
    }

    @discardableResult
    func set(_ rows: Int, for projectID: String) -> Int {
        let value = max(0, rows)
        var next = saved
        next.counts[projectID] = value
        next.pending[projectID] = value
        update(next)
        onChange?(projectID, value)
        scheduleSend()
        return value
    }

    // MARK: Sending

    private func scheduleSend() {
        sendTask?.cancel()
        sendTask = Task { [delay] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await sendPending()
        }
    }

    /// Sends every queued count now. Ones that fail stay queued. Safe to call any time.
    func sendPending() async {
        for (projectID, value) in saved.pending {
            do {
                try await send(value, projectID)
                // Only clear it if no newer tap came in while this was on its way.
                if saved.pending[projectID] == value {
                    var next = saved
                    next.pending[projectID] = nil
                    update(next)
                }
                unsentAfterTrying.remove(projectID)
            } catch {
                unsentAfterTrying.insert(projectID)
                logger.info("Row count for a project kept on the phone: \(error.localizedDescription, privacy: .public)")
            }
        }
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
