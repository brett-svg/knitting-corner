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
    private let offline: OfflineResponses?
    /// True when the last project/pattern reply came from the phone because the network failed.
    private(set) var lastReplyWasSaved = false
    private let logger = Logger(subsystem: "com.brettmeadors.KnitCorner", category: "API")

    init(
        baseURL: URL = APIClient.productionBaseURL,
        token: String? = nil,
        transport: @escaping Transport = { try await URLSession.shared.data(for: $0) },
        offline: OfflineResponses? = .shared
    ) {
        self.baseURL = baseURL
        self.token = token
        self.transport = transport
        self.offline = offline
    }

    // MARK: Endpoints

    func signIn(email: String, password: String) async throws -> AuthResponse {
        try await send("POST", "api/auth/signin", body: Credentials(email: email, password: password))
    }

    func signUp(email: String, password: String, invite: String? = nil) async throws -> AuthResponse {
        try await send("POST", "api/auth/signup",
                       body: Credentials(email: email, password: password, invite: invite))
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

    // MARK: Adding yarn

    /// Claude reads the label server-side (and matches it on Ravelry). The fallback when the
    /// phone can't read it. `images` are JPEG data URLs.
    func scanLabel(images: [String]) async throws -> ResolvedLabelResponse {
        struct Body: Encodable { let images: [String] }
        return try await send("POST", "api/scan-yarn-label", body: Body(images: images))
    }

    /// Matches a label the phone read against Ravelry. Only text is sent, no photo.
    func resolveOnRavelry(_ label: YarnLabel) async throws -> ResolvedLabelResponse {
        struct Body: Encodable { let label: YarnLabel }
        return try await send("POST", "api/ravelry/resolve", body: Body(label: label))
    }

    func saveYarn(_ request: SaveYarnRequest) async throws -> SaveYarnResult {
        struct Saved: Decodable { let id: String }
        struct Conflict: Decodable { let duplicate: DuplicateYarn }
        let (data, http) = try await exchange("POST", "api/yarns", body: request)
        switch http.statusCode {
        case 200..<300:
            return .saved(id: try decode(Saved.self, from: data, context: "POST /api/yarns").id)
        case 409:
            return .duplicate(try decode(Conflict.self, from: data, context: "POST /api/yarns").duplicate)
        default:
            throw Self.error(status: http.statusCode, data: data)
        }
    }

    func setSkeins(_ skeins: Int, forYarn id: String) async throws {
        struct Body: Encodable { let skeins: Int }
        let _: OKResponse = try await send("PATCH", "api/yarns/\(id)", body: Body(skeins: skeins))
    }

    // MARK: Editing yarn

    /// Sends only the fields that changed, so an edit never overwrites something it didn't touch.
    func updateYarn(id: String, _ patch: FieldPatch) async throws {
        let _: OKResponse = try await send("PATCH", "api/yarns/\(id)", body: patch)
    }

    func deleteYarn(id: String) async throws {
        let _: OKResponse = try await send("DELETE", "api/yarns/\(id)")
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

    // Internal (not private) so each feature can keep its endpoints in its own
    // `extension APIClient` file, next to the screens that use them.

    private struct NoBody: Encodable {}
    struct OKResponse: Decodable { let ok: Bool }

    func send<Response: Decodable>(_ method: String, _ path: String) async throws -> Response {
        try await send(method, path, body: Optional<NoBody>.none)
    }

    /// For endpoints that reply `{ "ok": true }`.
    func sendExpectingOK<Body: Encodable>(_ method: String, _ path: String, body: Body?) async throws {
        let _: OKResponse = try await send(method, path, body: body)
    }

    func sendExpectingOK(_ method: String, _ path: String) async throws {
        let _: OKResponse = try await send(method, path)
    }

    /// Sends `multipart/form-data` (file uploads) and decodes the JSON reply.
    func sendMultipart<Response: Decodable>(_ path: String, form: MultipartForm) async throws -> Response {
        var request = authorizedRequest("POST", path)
        request.setValue("multipart/form-data; boundary=\(form.boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = form.encoded()
        let (data, http) = try await perform(request, label: "POST /\(path)")
        guard (200..<300).contains(http.statusCode) else { throw Self.error(status: http.statusCode, data: data) }
        return try decode(Response.self, from: data, context: "POST /\(path)")
    }

    /// Fetches raw bytes (a PDF, say) with the token attached. `path` may start with "/".
    func downloadData(path: String) async throws -> Data {
        try await rawData(authorizedRequest("GET", trimmedPath(path)))
    }

    /// POSTs JSON and returns the raw reply (e.g. a generated PDF).
    func downloadData<Body: Encodable>(posting body: Body, to path: String) async throws -> Data {
        var request = authorizedRequest("POST", trimmedPath(path))
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return try await rawData(request)
    }

    private func trimmedPath(_ path: String) -> String {
        path.hasPrefix("/") ? String(path.dropFirst()) : path
    }

    private func rawData(_ request: URLRequest) async throws -> Data {
        var request = request
        // Private files (pattern PDFs, label sheets) stay out of the shared URL cache, which
        // isn't cleared per account. PatternPDFCache keeps PDFs for offline use instead.
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        let label = "\(request.httpMethod ?? "GET") \(request.url?.path() ?? "")"
        let (data, http) = try await perform(request, label: label)
        guard (200..<300).contains(http.statusCode) else { throw Self.error(status: http.statusCode, data: data) }
        return data
    }

    func send<Body: Encodable, Response: Decodable>(
        _ method: String, _ path: String, body: Body?
    ) async throws -> Response {
        let keeps = method == "GET" && OfflineResponses.isKept(path) ? offline : nil
        let data: Data
        let http: HTTPURLResponse
        do {
            (data, http) = try await exchange(method, path, body: body)
        } catch APIError.network(let code) {
            // A cancelled request (the screen went away) isn't "offline": don't show saved data.
            if code == .cancelled || Task.isCancelled { throw CancellationError() }
            // No signal: fall back to the last reply saved on the phone, if there is one.
            if let keeps, let saved = keeps.saved(for: path),
               let reply = try? JSONDecoder().decode(Response.self, from: saved) {
                lastReplyWasSaved = true
                return reply
            }
            throw APIError.network(code)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw Self.error(status: http.statusCode, data: data)
        }
        let reply = try decode(Response.self, from: data, context: "\(method) /\(path)")
        if let keeps {
            keeps.save(data, for: path)
            lastReplyWasSaved = false
        }
        return reply
    }

    private func decode<Response: Decodable>(_ type: Response.Type, from data: Data, context: String) throws -> Response {
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            logger.error("\(context) returned undecodable JSON: \(error)")
            throw APIError.invalidResponse
        }
    }

    /// One round trip without interpreting the status code, for endpoints where a
    /// non-2xx reply carries data (e.g. 409 duplicate on save).
    private func exchange<Body: Encodable>(
        _ method: String, _ path: String, body: Body?
    ) async throws -> (Data, HTTPURLResponse) {
        var request = authorizedRequest(method, path)
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        return try await perform(request, label: "\(method) /\(path)")
    }

    /// `path` may carry a query string ("api/x?id=1"); it's split off so it isn't percent-encoded.
    private func authorizedRequest(_ method: String, _ path: String) -> URLRequest {
        let parts = path.split(separator: "?", maxSplits: 1)
        var url = baseURL.appending(path: String(parts.first ?? ""))
        if parts.count == 2, var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            components.percentEncodedQuery = String(parts[1])
            url = components.url ?? url
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func perform(_ request: URLRequest, label: String) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport(request)
        } catch let error as URLError {
            logger.error("\(label) failed: \(error.code.rawValue)")
            throw APIError.network(error.code)
        }
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        return (data, http)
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
