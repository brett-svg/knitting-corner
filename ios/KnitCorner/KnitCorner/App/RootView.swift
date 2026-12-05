import SwiftData
import SwiftUI

/// Chooses the top-level screen from the sign-in state.
struct RootView: View {
    @Environment(AuthModel.self) private var auth
    @Environment(\.modelContext) private var context
    @Environment(RowCounting.self) private var counting
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // A ZStack (not a Group) so `.task` attaches once to this container. On a Group it would
        // attach to each child and re-run every time the screen switches.
        ZStack {
            switch auth.phase {
            case .restoring:
                ProgressView("Signing in…")
            case .unreachable(let message):
                ContentUnavailableView {
                    Label("Can't Reach \(Brand.appName)", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try Again") { Task { await auth.restore() } }
                        .buttonStyle(.borderedProminent)
                    Button("Sign Out", role: .destructive) { auth.signOut() }
                }
            case .signedOut:
                SignInView()
            case .mustChangePassword(let user):
                ChangePasswordView(email: user.email)
            case .signedIn(let user):
                MainTabView(user: user)
            }
        }
        .task { await auth.restore() }
        // Counts made with no signal go out when the app comes back.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, counting.hasUnsent { Task { await counting.sendPending() } }
        }
        .onChange(of: auth.phase) { _, phase in
            // Nothing of the previous account stays on the phone after sign-out.
            if phase == .signedOut {
                try? StashSync.wipe(context)
                ImageSession.shared.configuration.urlCache?.removeAllCachedResponses()
                PatternPDFCache.removeAll()
                OfflineResponses.shared.removeAll()
                counting.reset()
                LiveCounter.stop()
                KnittingNotes.removeAll()
                URLCache.shared.removeAllCachedResponses()
                BinLabelsFile.remove()
            }
        }
    }
}
