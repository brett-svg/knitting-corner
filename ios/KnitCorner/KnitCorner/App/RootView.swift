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
        // Coming back: renew an offline session, then send counts made with no signal.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                await auth.renewIfOffline()
                if counting.hasUnsent { await counting.sendPending() }
            }
        }
        .onChange(of: auth.phase) { _, phase in
            switch phase {
            case .signedOut:
                // Copies of server data go at any sign-out.
                try? StashSync.wipe(context)
                ImageSession.shared.configuration.urlCache?.removeAllCachedResponses()
                PatternPDFCache.removeAll()
                OfflineResponses.shared.removeAll()
                LiveCounter.stop()
                URLCache.shared.removeAllCachedResponses()
                BinLabelsFile.remove()
                // What exists only on this phone (notes, unsent counts) goes only when the person
                // chose to sign out; after an expired session they'll want it back.
                if auth.lastSignOutReason == .chose { wipePhoneOnlyData() }
            case .signedIn(let user), .mustChangePassword(let user):
                // A different account on this phone: the previous one's notes and counts go.
                if let owner = PhoneDataOwner.id, owner != user.id { wipePhoneOnlyData() }
                PhoneDataOwner.id = user.id
                if counting.hasUnsent { Task { await counting.sendPending() } }
            default:
                break
            }
        }
    }

    private func wipePhoneOnlyData() {
        counting.reset()
        KnittingNotes.removeAll()
        PhoneDataOwner.id = nil
    }
}

/// Which account the phone-only data (pattern notes, unsent counts) belongs to.
enum PhoneDataOwner {
    static var id: String? {
        get { UserDefaults.standard.string(forKey: "phoneDataOwner") }
        set { UserDefaults.standard.set(newValue, forKey: "phoneDataOwner") }
    }
}
