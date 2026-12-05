import Foundation
import Synchronization
@testable import KnitCorner

/// A fake network: answers each request from a table keyed by path and records what was sent.
final class StubTransport: Sendable {
    struct Reply: Sendable {
        var status: Int
        var json: String
    }

    private let replies: Mutex<[String: Reply]>
    private let sent = Mutex<[URLRequest]>([])
    private let failure: URLError.Code?

    init(_ replies: [String: Reply] = [:], failWith failure: URLError.Code? = nil) {
        self.replies = Mutex(replies)
        self.failure = failure
    }

    var requests: [URLRequest] { sent.withLock { $0 } }

    var transport: APIClient.Transport {
        { [self] request in
            sent.withLock { $0.append(request) }
            if let failure { throw URLError(failure) }
            let path = request.url?.path() ?? ""
            let reply = replies.withLock { $0[path] } ?? Reply(status: 404, json: #"{"error":"Not found"}"#)
            let response = HTTPURLResponse(url: request.url!, statusCode: reply.status,
                                           httpVersion: nil, headerFields: nil)!
            return (Data(reply.json.utf8), response)
        }
    }

    @MainActor
    func client(token: String? = nil, offline: OfflineResponses? = nil) -> APIClient {
        APIClient(baseURL: URL(string: "https://example.test")!, token: token, transport: transport, offline: offline)
    }
}

extension StubTransport.Reply {
    static func auth(token: String, mustChange: Bool = false) -> Self {
        .init(status: 200, json: """
            {"ok":true,"user":{"id":"u1","email":"knitter@example.com","mustChangePassword":\(mustChange)},"token":"\(token)"}
            """)
    }
    static func error(_ status: Int, _ message: String) -> Self {
        .init(status: status, json: #"{"error":"\#(message)"}"#)
    }
}
