import Foundation

/// Everything that can go wrong talking to the server, phrased for the person using the app.
nonisolated enum APIError: Error, Equatable, LocalizedError {
    /// The token is missing, expired, or revoked (HTTP 401).
    case unauthorized(message: String)
    /// The account has a temporary password and must change it first (HTTP 403).
    case passwordChangeRequired
    /// The server rejected the request and explained why, e.g. "Email or password is incorrect."
    case server(status: Int, message: String)
    /// No connection, timed out, etc.
    case network(URLError.Code)
    /// The server answered with something the app doesn't understand.
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .unauthorized(let message), .server(_, let message):
            message
        case .passwordChangeRequired:
            String(localized: "Please choose a new password to continue.")
        case .network(.notConnectedToInternet), .network(.networkConnectionLost):
            String(localized: "You're offline. Check your connection and try again.")
        case .network(.timedOut):
            String(localized: "The server took too long to respond. Try again in a moment.")
        case .network:
            String(localized: "Couldn't reach \(Brand.appName). Try again in a moment.")
        case .invalidResponse:
            String(localized: "Something went wrong on our end. Try again in a moment.")
        }
    }
}
