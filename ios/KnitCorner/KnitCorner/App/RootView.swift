import SwiftUI

/// Chooses the top-level screen from the sign-in state.
struct RootView: View {
    @Environment(AuthModel.self) private var auth

    var body: some View {
        // A ZStack (not a Group) so `.task` attaches once to this container. On a Group it would
        // attach to each child and re-run every time the screen switches.
        ZStack {
            switch auth.phase {
            case .restoring:
                ProgressView("Signing in…")
            case .unreachable(let message):
                ContentUnavailableView {
                    Label("Can't Reach Knit Corner", systemImage: "wifi.exclamationmark")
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
    }
}
