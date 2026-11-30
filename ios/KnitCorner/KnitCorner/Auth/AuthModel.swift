import Foundation
import Observation
import os

/// Who is signed in, and the actions that change it.
///
/// `@Observable` makes SwiftUI views that read `phase` redraw automatically when it changes.
/// One instance is created in `KnitCornerApp` and handed down through the environment.
@Observable
final class AuthModel {
    enum Phase: Equatable {
        /// Checking a saved token with the server at launch.
        case restoring
        /// The server couldn't be reached while checking a saved token. The token is kept.
        case unreachable(message: String)
        case signedOut
        /// Signed in with a temporary password; nothing else is allowed until it's changed.
        case mustChangePassword(User)
        case signedIn(User)
    }

    private(set) var phase: Phase = .restoring

    /// The account when fully signed in, otherwise nil.
    var signedInUser: User? {
        if case .signedIn(let user) = phase { user } else { nil }
    }

    let api: APIClient
    private let tokens: TokenStore
    private var isRestoring = false
    private let logger = Logger(subsystem: "com.brettmeadors.KnitCorner", category: "Auth")

    init(api: APIClient = APIClient(), tokens: TokenStore = KeychainTokenStore()) {
        self.api = api
        self.tokens = tokens
    }

    /// Called at launch: if a token was saved, trade it for a fresh one. Tokens last 30 days,
    /// so opening the app at least that often keeps you signed in indefinitely.
    ///
    /// Only runs at launch or as a retry after `.unreachable`; once signed in or out it does nothing,
    /// so a stray second call can't knock the app back to the "Signing in…" screen.
    func restore() async {
        switch phase {
        case .restoring, .unreachable: break
        case .signedOut, .mustChangePassword, .signedIn: return
        }
        guard !isRestoring else { return }
        isRestoring = true
        defer { isRestoring = false }

        let saved: String?
        do {
            saved = try tokens.load()
        } catch {
            logger.error("Couldn't read the saved token: \(error)")
            saved = nil
        }
        guard let saved else {
            phase = .signedOut
            return
        }

        phase = .restoring
        api.token = saved
        do {
            try accept(try await api.refresh())
        } catch let error as APIError {
            switch error {
            case .network, .invalidResponse:
                phase = .unreachable(message: error.localizedDescription)
            default:
                // Expired, revoked, or the account is gone: start over at sign-in.
                discardSession()
            }
        } catch {
            discardSession()
        }
    }

    func signIn(email: String, password: String) async throws {
        try accept(try await api.signIn(email: email, password: password))
    }

    func signUp(email: String, password: String, invite: String? = nil) async throws {
        try accept(try await api.signUp(email: email, password: password, invite: invite))
    }

    /// Replaces a temporary password. The server issues a new token without the flag.
    func changePassword(current: String, new: String) async throws {
        guard case .mustChangePassword(let user) = phase else { return }
        let response = try await api.changePassword(current: current, new: new)
        try store(response.token)
        var updated = user
        updated.mustChangePassword = false
        phase = .signedIn(updated)
    }

    func signOut() {
        discardSession()
    }

    /// Lets any screen report a 401 or 403 from its own request so the app can react.
    func handle(_ error: Error) {
        switch error as? APIError {
        case .unauthorized:
            discardSession()
        case .passwordChangeRequired:
            if case .signedIn(let user) = phase { phase = .mustChangePassword(user) }
        default:
            break
        }
    }

    // MARK: Private

    private func accept(_ response: AuthResponse) throws {
        try store(response.token)
        phase = response.user.needsPasswordChange
            ? .mustChangePassword(response.user)
            : .signedIn(response.user)
    }

    private func store(_ token: String) throws {
        try tokens.save(token)
        api.token = token
    }

    private func discardSession() {
        api.token = nil
        do {
            try tokens.delete()
        } catch {
            logger.error("Couldn't delete the saved token: \(error)")
        }
        phase = .signedOut
    }
}
