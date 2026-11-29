import Foundation
import os

/// Sends requests to the Knit Corner backend and decodes the replies.
///
/// It holds the current session token and attaches it as `Authorization: Bearer …`.
/// It does not decide what a 401 means for the app. `AuthModel` does that.
final class APIClient {
    /// Performs one HTTP round trip. Production uses `URLSession`; tests pass a stub.
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    static let productionBaseURL = URL(string: "https://knit.meadors.io")!

    let baseURL: URL
    var token: String?
    private let transport: Transport
    private let logger = Logger(subsystem: "com.brettmeadors.KnitCorner", category: "API")

    init(
        baseURL: URL = APIClient.productionBaseURL,
        token: String? = nil,
        transport: @escaping Transport = { try await URLSession.shared.data(for: $0) }
    ) {
        self.baseURL = baseURL
        self.token = token
        self.transport = transport
    }

    // MARK: Endpoints

    func signIn(email: String, password: String) async throws -> AuthResponse {
        try await send("POST", "api/auth/signin", body: Credentials(email: email, password: password))
    }

    func signUp(email: String, password: String) async throws -> AuthResponse {
        try await send("POST", "api/auth/signup", body: Credentials(email: email, password: password))
    }

    /// Swaps the current token for a fresh 30-day one.
    func refresh() async throws -> AuthResponse {
        try await send("POST", "api/auth/refresh")
    }

    func changePassword(current: String, new: String) async throws -> TokenResponse {
        try await send("POST", "api/auth/change-password",
                       body: PasswordChange(currentPassword: current, newPassword: new))
    }

    func me() async throws -> MeResponse {
        try await send("GET", "api/me")
    }

    func yarns() async throws -> YarnsResponse {
        try await send("GET", "api/yarns")
    }

    func yarn(id: String) async throws -> YarnDetailResponse {
        try await send("GET", "api/yarns/\(id)")
    }

    /// A request for a private file (e.g. a yarn photo) with the Bearer token attached.
    /// `path` is the relative URL the server returns, like `/api/files/…`.
    /// The files never change, so a cached copy is always good.
    func fileRequest(path: String?) -> URLRequest? {
        guard let path, !path.isEmpty else { return nil }
        let trimmed = path.hasPrefix("/") ? String(path.dropFirst()) : path
        var request = URLRequest(url: baseURL.appending(path: trimmed))
        request.cachePolicy = .returnCacheDataElseLoad
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    // MARK: Plumbing

    private struct NoBody: Encodable {}

    private func send<Response: Decodable>(_ method: String, _ path: String) async throws -> Response {
        try await send(method, path, body: Optional<NoBody>.none)
    }

    private func send<Body: Encodable, Response: Decodable>(
        _ method: String, _ path: String, body: Body?
    ) async throws -> Response {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport(request)
        } catch let error as URLError {
            logger.error("\(method) /\(path) failed: \(error.code.rawValue)")
            throw APIError.network(error.code)
        }

        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw Self.error(status: http.statusCode, data: data)
        }
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            logger.error("\(method) /\(path) returned undecodable JSON: \(error)")
            throw APIError.invalidResponse
        }
    }

    private static func error(status: Int, data: Data) -> APIError {
        let message = (try? JSONDecoder().decode(ServerErrorBody.self, from: data))?.error
        switch (status, message) {
        case (401, _):
            return .unauthorized(message: message ?? String(localized: "Please sign in again."))
        case (403, "Password change required"):
            return .passwordChangeRequired
        case (_, let message?):
            return .server(status: status, message: message)
        default:
            return .invalidResponse
        }
    }
}
