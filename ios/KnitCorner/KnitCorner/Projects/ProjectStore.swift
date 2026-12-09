import Foundation
import Observation

/// The project list, loaded from the server. Shared by the list and detail screens so a change
/// made on one shows on the other.
@Observable
final class ProjectStore {
    private(set) var projects: [ProjectDTO] = []
    private(set) var errorMessage: String?
    private(set) var hasLoaded = false
    /// Showing what was saved on the phone, because the server couldn't be reached.
    private(set) var isOffline = false

    struct StatusSection: Identifiable {
        let status: ProjectStatus
        let projects: [ProjectDTO]
        var id: ProjectStatus { status }
    }

    /// On the needles first, then planned, paused, finished. Empty groups are left out.
    var sections: [StatusSection] { Self.sections(for: projects) }

    static func sections(for projects: [ProjectDTO]) -> [StatusSection] {
        ProjectStatus.allCases.compactMap { status in
            let matching = projects.filter { $0.status == status }
            return matching.isEmpty ? nil : StatusSection(status: status, projects: matching)
        }
    }

    var active: [ProjectDTO] { projects.filter { $0.status == .active } }

    func refresh(auth: AuthModel, counting: RowCounting? = nil) async {
        let started = Date.now
        do {
            projects = try await auth.api.projects()
            // Counts only from a fresh list: the copy saved for offline use can be older than
            // what this phone (or the website) has counted since.
            if !auth.api.lastReplyWasSaved {
                counting?.merge(projects, fetchedAt: started, isComplete: true)
            }
            isOffline = auth.api.lastReplyWasSaved
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
        hasLoaded = true
    }

    /// Shows a change right away, before the next refresh.
    func replace(_ project: ProjectDTO) {
        if let i = projects.firstIndex(where: { $0.id == project.id }) { projects[i] = project }
    }

    func remove(id: String) {
        projects.removeAll { $0.id == id }
    }
}
