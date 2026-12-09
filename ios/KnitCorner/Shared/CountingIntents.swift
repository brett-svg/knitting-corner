import ActivityKit
import AppIntents
import Foundation

// Counting from Siri, Shortcuts, the Action Button, Control Center and the Lock Screen.
//
// These are LiveActivityIntents, so the system runs perform() in the app's process even when the
// button is in the widget extension. The extension compiles them only so its buttons can name
// them (WIDGET_EXTENSION); the work happens in the app, through RowCounting.
//
// The type names, parameter names and entity ids are a public contract: saved shortcuts store them.

/// A project, as Siri and Shortcuts see it.
struct ProjectEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Project"
    static let defaultQuery = ProjectEntityQuery()

    /// The server's project id: the same on every device.
    let id: String
    @Property(title: "Name") var name: String

    init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ProjectEntityQuery: EntityQuery {
    #if !WIDGET_EXTENSION
    @Dependency private var counting: RowCounting
    #endif

    init() {}

    func entities(for identifiers: [String]) async throws -> [ProjectEntity] {
        #if WIDGET_EXTENSION
        return []
        #else
        let names = await counting.saved.names
        return identifiers.compactMap { id in names[id].map { ProjectEntity(id: id, name: $0) } }
        #endif
    }

    /// The projects this iPhone has seen, the one being counted first.
    func suggestedEntities() async throws -> [ProjectEntity] {
        #if WIDGET_EXTENSION
        return []
        #else
        let (names, current) = await (counting.saved.names, counting.saved.currentProjectID)
        return names.map { ProjectEntity(id: $0.key, name: $0.value) }
            .sorted { ($0.id == current ? 0 : 1, $0.name) < ($1.id == current ? 0 : 1, $1.name) }
        #endif
    }
}

/// Something Siri can say back when there's nothing to count yet.
nonisolated enum CountingError: Error, CustomLocalizedStringResourceConvertible {
    case noProject

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noProject: "Open a project's row counter in Purlfolio first, so it knows what to count."
        }
    }
}

/// "Add a row": adds one to the project being counted (or the one named).
struct AddRowIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Add a Row"
    static let description = IntentDescription("Adds a row to your project's row counter.")

    @Parameter(title: "Project") var project: ProjectEntity?

    #if !WIDGET_EXTENSION
    @Dependency private var counting: RowCounting
    #endif

    init() {}
    init(project: ProjectEntity) { self.project = project }

    static var parameterSummary: some ParameterSummary { Summary("Add a row to \(\.$project)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        #if WIDGET_EXTENSION
        return .result(value: 0, dialog: "")
        #else
        let id = try projectID()
        let rows = counting.add(1, to: id)
        // Siri and the Lock Screen allow only a short time; the count is already saved on the
        // phone, so don't wait long for the network (it goes later if this doesn't finish).
        await counting.sendPending(within: .seconds(4))
        return .result(value: rows, dialog: "Row \(rows)")
        #endif
    }

    #if !WIDGET_EXTENSION
    @MainActor private func projectID() throws -> String {
        if let project { return project.id }
        guard let current = counting.currentProject else { throw CountingError.noProject }
        return current.id
    }
    #endif
}

/// "Take back a row": for a miscount.
struct TakeBackRowIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Take Back a Row"
    static let description = IntentDescription("Takes one row off your project's row counter.")

    @Parameter(title: "Project") var project: ProjectEntity?

    #if !WIDGET_EXTENSION
    @Dependency private var counting: RowCounting
    #endif

    init() {}
    init(project: ProjectEntity) { self.project = project }

    static var parameterSummary: some ParameterSummary { Summary("Take back a row from \(\.$project)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        #if WIDGET_EXTENSION
        return .result(value: 0, dialog: "")
        #else
        let id: String
        if let project { id = project.id } else {
            guard let current = counting.currentProject else { throw CountingError.noProject }
            id = current.id
        }
        let rows = counting.add(-1, to: id)
        await counting.sendPending(within: .seconds(4))
        return .result(value: rows, dialog: "Back to row \(rows)")
        #endif
    }
}

#if !WIDGET_EXTENSION
/// "What row am I on?" App only: it isn't a Live Activity intent, so a copy in the widget
/// extension could be the one the system runs, and there it can't read the count.
struct CurrentRowIntent: AppIntent {
    static let title: LocalizedStringResource = "Current Row"
    static let description = IntentDescription("Tells you which row you're on.")

    @Parameter(title: "Project") var project: ProjectEntity?

    #if !WIDGET_EXTENSION
    @Dependency private var counting: RowCounting
    #endif

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        #if WIDGET_EXTENSION
        return .result(value: 0, dialog: "")
        #else
        let id: String, name: String
        if let project { (id, name) = (project.id, project.name) } else {
            guard let current = counting.currentProject else { throw CountingError.noProject }
            (id, name) = current
        }
        let rows = counting.rows(for: id, server: nil)
        return .result(value: rows, dialog: "\(name) is on row \(rows).")
        #endif
    }
}

#endif

/// The Lock Screen counter's close button.
nonisolated struct StopCountingOnLockScreenIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop Counting on Lock Screen"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        for activity in Activity<RowCounterAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        return .result()
    }
}
