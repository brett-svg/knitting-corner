import AppIntents
import os
import SwiftData
import SwiftUI

@main
struct KnitCornerApp: App {
    @State private var auth: AuthModel
    /// Row counts, shared by the counter screen and Siri/Control Center/Lock Screen (see RowCounting).
    @State private var counting: RowCounting
    /// The on-device database (SwiftData) holding the offline copy of the stash.
    private let modelContainer: ModelContainer
    private var labelReader: any LabelReader = OnDeviceLabelReader()
    private var usesSampleLabelPhoto = false

    init() {
        let tokens = KeychainTokenStore()
        var auth: AuthModel
        var countsFile: URL? = RowCounting.defaultFile
        #if DEBUG
        if CommandLine.arguments.contains("-resetSession") {
            try? tokens.delete()
        }
        // UI tests pass these launch arguments to start in a known state.
        if CommandLine.arguments.contains("-uiTestSignedIn") {
            auth = UITestSupport.signedInAuthModel()
            countsFile = nil
            KnittingNotes.removeAll()
            modelContainer = Self.makeContainer(inMemory: true)
            labelReader = UITestSupport.FakeLabelReader()
            usesSampleLabelPhoto = true
        } else {
            auth = AuthModel(tokens: tokens)
            modelContainer = Self.makeContainer(inMemory: false)
        }
        #else
        auth = AuthModel(tokens: tokens)
        modelContainer = Self.makeContainer(inMemory: false)
        #endif
        let counting = RowCounting(file: countsFile) { [auth] rows, projectID in
            // Not signed in (yet): keep the count on the phone; it goes once there's a session.
            guard auth.api.token != nil else { throw RowCounting.NotSignedIn() }
            do {
                try await auth.api.setRowCount(rows, forProject: projectID)
            } catch {
                auth.handle(error)  // a 401 on a signed-in session signs out
                throw error
            }
        }
        // Keep the Lock Screen counter in step with every count, however it was made.
        counting.onChange = { projectID, rows in LiveCounter.update(projectID: projectID, rows: rows) }
        _auth = State(initialValue: auth)
        _counting = State(initialValue: counting)
        // Siri and Control Center can launch the app with no screen: register before anything runs.
        AppDependencyManager.shared.add(dependency: counting)
    }

    private static func makeContainer(inMemory: Bool) -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        do {
            return try ModelContainer(for: StashYarn.self, configurations: configuration)
        } catch {
            // The cache is disposable: if the stored copy can't be opened (e.g. after a model
            // change), fall back to memory; the stash simply re-downloads.
            Logger(subsystem: "com.brettmeadors.KnitCorner", category: "Storage")
                .error("Couldn't open the stash cache: \(error)")
            do {
                return try ModelContainer(for: StashYarn.self,
                                          configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            } catch {
                fatalError("Couldn't create even an in-memory store: \(error)")
            }
        }
    }

    /// True when the app is only hosting unit tests (`KnitCornerTests`). Xcode sets this variable
    /// for the host app; UI tests launch the app normally and don't. Skipping the real UI keeps
    /// unit test runs fast and off the network.
    private static let isHostingUnitTests =
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    var body: some Scene {
        WindowGroup {
            if Self.isHostingUnitTests {
                Color.clear
            } else {
                RootView()
                    .environment(auth)
                    .environment(counting)
                    .modelContainer(modelContainer)
                    .environment(\.labelReader, labelReader)
                    .environment(\.usesSampleLabelPhoto, usesSampleLabelPhoto)
            }
        }
    }
}
