import Foundation

// Shapes of the JSON the backend sends and receives. Field names match the
// server exactly, so the default Codable synthesis works without key mapping.
// See README.md "API for the iOS app" and app/api/auth/*.

/// The signed-in account, as returned by the auth endpoints and `GET /api/me`.
nonisolated struct User: Codable, Equatable, Sendable {
    let id: String
    let email: String
    /// True for accounts created with a temporary password. Sign-up omits it.
    var mustChangePassword: Bool?

    var needsPasswordChange: Bool { mustChangePassword == true }
}

/// Stash totals shown on the home screen.
nonisolated struct StashStats: Codable, Equatable, Sendable {
    let skeins: Int
    let yardage: Double
    let brands: Int
    let projects: Int
}

nonisolated struct Credentials: Encodable, Sendable {
    let email: String
    let password: String
    /// Sign-up only: the invite code someone was given. Omitted from the JSON when nil.
    var invite: String? = nil
    /// Asks the server for a Bearer token in the body instead of a cookie.
    let token = true
}

nonisolated struct PasswordChange: Encodable, Sendable {
    let currentPassword: String
    let newPassword: String
}

nonisolated struct AuthResponse: Decodable, Sendable {
    let user: User
    let token: String
}

nonisolated struct TokenResponse: Decodable, Sendable {
    let token: String
}

nonisolated struct MeResponse: Decodable, Sendable {
    let user: User
    let stats: StashStats
}

/// The `{ "error": "…" }` body every failing endpoint returns.
nonisolated struct ServerErrorBody: Decodable, Sendable {
    let error: String
}
