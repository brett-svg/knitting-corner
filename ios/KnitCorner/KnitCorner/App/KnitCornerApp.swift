import SwiftUI

@main
struct KnitCornerApp: App {
    @State private var auth: AuthModel

    init() {
        let tokens = KeychainTokenStore()
        #if DEBUG
        // UI tests pass these launch arguments to start in a known state.
        if CommandLine.arguments.contains("-uiTestSignedIn") {
            _auth = State(initialValue: UITestSupport.signedInAuthModel())
            return
        }
        if CommandLine.arguments.contains("-resetSession") {
            try? tokens.delete()
        }
        #endif
        _auth = State(initialValue: AuthModel(tokens: tokens))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(auth)
        }
    }
}
