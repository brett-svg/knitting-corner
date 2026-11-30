import os
import SwiftData
import SwiftUI

@main
struct KnitCornerApp: App {
    @State private var auth: AuthModel
    /// The on-device database (SwiftData) holding the offline copy of the stash.
    private let modelContainer: ModelContainer
    private var labelReader: any LabelReader = OnDeviceLabelReader()
    private var usesSampleLabelPhoto = false

    init() {
        let tokens = KeychainTokenStore()
        #if DEBUG
        // UI tests pass these launch arguments to start in a known state.
        if CommandLine.arguments.contains("-uiTestSignedIn") {
            _auth = State(initialValue: UITestSupport.signedInAuthModel())
            modelContainer = Self.makeContainer(inMemory: true)
            labelReader = UITestSupport.FakeLabelReader()
            usesSampleLabelPhoto = true
            return
        }
        if CommandLine.arguments.contains("-resetSession") {
            try? tokens.delete()
        }
        #endif
        _auth = State(initialValue: AuthModel(tokens: tokens))
        modelContainer = Self.makeContainer(inMemory: false)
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
                    .modelContainer(modelContainer)
                    .environment(\.labelReader, labelReader)
                    .environment(\.usesSampleLabelPhoto, usesSampleLabelPhoto)
            }
        }
    }
}
