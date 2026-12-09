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

    /// Why the last sign-out happened. Data that lives only on this phone (pattern notes, unsent
    /// row counts) is wiped when the person chooses to sign out, not when a session simply expires.
    enum SignOutReason { case chose, expired }
    private(set) var lastSignOutReason = SignOutReason.chose

    /// True when the app opened with no connection and is running on what's saved on the phone.
    /// The token is renewed (`renewIfOffline`) once the server can be reached.
    private(set) var isOfflineSession = false

    /// The account when fully signed in, otherwise nil.
    var signedInUser: User? {
        if case .signedIn(let user) = phase { user } else { nil }
    }

    let api: APIClient
    private let tokens: TokenStore
    private var isRestoring = false
    private let logger = Logger(subsystem: "com.brettmeadors.KnitCorner", category: "Auth")

    init(api: APIClient = APIClient(), tokens: TokenStore = KeychainTokenStore(),
         lastUser: LastUserStore = LastUserStore()) {
        self.api = api
        self.tokens = tokens
        self.lastUser = lastUser
        // Load the saved token now, not only in restore(): Siri, Control Center and the Lock Screen
        // can launch the app in the background, with no screen, and send a request straight away.
        if api.token == nil, let saved = try? tokens.load() { api.token = saved }
    }

    private let lastUser: LastUserStore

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
                // No connection: if this phone was signed in, carry on with what's saved on it.
                if let user = lastUser.load() {
                    isOfflineSession = true
                    phase = .signedIn(user)
                } else {
                    phase = .unreachable(message: error.localizedDescription)
                }
            default:
                // Expired, revoked, or the account is gone: start over at sign-in.
                discardSession(reason: .expired)
            }
        } catch {
            discardSession(reason: .expired)
        }
    }

    /// After an offline launch: renew the token once the server answers.
    func renewIfOffline() async {
        guard isOfflineSession, !isRestoring else { return }
        isRestoring = true
        defer { isRestoring = false }
        do {
            try accept(try await api.refresh())
            isOfflineSession = false
        } catch let error as APIError {
            if case .network = error { return }  // still offline; try again later
            if case .invalidResponse = error { return }
            discardSession(reason: .expired)
        } catch {
            return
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
        discardSession(reason: .chose)
    }

    /// Lets any screen report a 401 or 403 from its own request so the app can react.
    func handle(_ error: Error) {
        switch error as? APIError {
        case .unauthorized:
            // Only a signed-in session can expire. While restoring (or already signed out) a 401
            // is about that request alone, not a reason to throw the saved token away.
            switch phase {
            case .signedIn, .mustChangePassword: discardSession(reason: .expired)
            default: break
            }
        case .passwordChangeRequired:
            if case .signedIn(let user) = phase { phase = .mustChangePassword(user) }
        default:
            break
        }
    }

    // MARK: Private

    private func accept(_ response: AuthResponse) throws {
        try store(response.token)
        lastUser.save(response.user)
        isOfflineSession = false
        phase = response.user.needsPasswordChange
            ? .mustChangePassword(response.user)
            : .signedIn(response.user)
    }

    private func store(_ token: String) throws {
        try tokens.save(token)
        api.token = token
    }

    private func discardSession(reason: SignOutReason) {
        lastSignOutReason = reason
        isOfflineSession = false
        if reason == .chose { lastUser.clear() }
        api.token = nil
        do {
            try tokens.delete()
        } catch {
            logger.error("Couldn't delete the saved token: \(error)")
        }
        phase = .signedOut
    }
}

/// The account last signed in on this phone (id and email), so the app can open with saved data
/// when there's no connection at launch. Not a secret; the token stays in the Keychain.
struct LastUserStore {
    var defaults: UserDefaults = .standard
    private let key = "lastSignedInUser"

    func load() -> User? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(User.self, from: $0) }
    }

    func save(_ user: User) {
        if let data = try? JSONEncoder().encode(user) { defaults.set(data, forKey: key) }
    }

    func clear() { defaults.removeObject(forKey: key) }
}
