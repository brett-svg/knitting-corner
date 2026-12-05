import ActivityKit
import Foundation

/// The Lock Screen / Dynamic Island row counter. The extension only draws it; the app updates it
/// whenever a count changes (see LiveCounter in the app).
nonisolated struct RowCounterAttributes: ActivityAttributes {
    /// Default Codable, so a future push update would decode too.
    struct ContentState: Codable, Hashable, Sendable {
        var rows: Int
    }

    var projectID: String
    var projectName: String
}
