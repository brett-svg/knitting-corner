import ActivityKit
import Foundation
import os

/// Starts, updates and ends the Lock Screen row counter (a Live Activity).
///
/// One at a time: starting one for another project ends the old one. iOS ends it after 8 hours
/// regardless; the person can also close it from the Lock Screen.
@MainActor
enum LiveCounter {
    private static let logger = Logger(subsystem: "com.brettmeadors.KnitCorner", category: "LiveCounter")

    static var isAvailable: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    static func isShowing(_ projectID: String) -> Bool {
        Activity<RowCounterAttributes>.activities.contains {
            $0.attributes.projectID == projectID && $0.activityState == .active
        }
    }

    static func start(projectID: String, name: String, rows: Int) {
        guard isAvailable else { return }
        Task {
            for activity in Activity<RowCounterAttributes>.activities where activity.attributes.projectID != projectID {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            guard !isShowing(projectID) else { return update(projectID: projectID, rows: rows) }
            do {
                _ = try Activity.request(
                    attributes: RowCounterAttributes(projectID: projectID, projectName: name),
                    content: ActivityContent(state: .init(rows: rows), staleDate: nil),
                    pushType: nil)
            } catch {
                logger.error("Couldn't start the Lock Screen counter: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Called on every count change (RowCounting.onChange).
    static func update(projectID: String, rows: Int) {
        Task {
            for activity in Activity<RowCounterAttributes>.activities where activity.attributes.projectID == projectID {
                await activity.update(ActivityContent(state: .init(rows: rows), staleDate: nil))
            }
        }
    }

    static func stop() {
        Task {
            for activity in Activity<RowCounterAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
