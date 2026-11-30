import Foundation

/// A `multipart/form-data` body: text fields plus files, as the pattern upload endpoints expect.
nonisolated struct MultipartForm: Sendable {
    let boundary = "KnitCorner-\(UUID().uuidString)"
    private var parts: [(name: String, filename: String?, contentType: String?, data: Data)] = []

    /// Adds a text field. Empty or nil values are skipped, which the server reads as "not given".
    mutating func add(_ name: String, _ value: String?) {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return }
        parts.append((name, nil, nil, Data(value.utf8)))
    }

    mutating func addFile(_ name: String, filename: String, contentType: String, data: Data) {
        parts.append((name, filename, contentType, data))
    }

    var fieldNames: [String] { parts.map(\.name) }

    func encoded() -> Data {
        var body = Data()
        for part in parts {
            var header = "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(part.name)\""
            if let filename = part.filename { header += "; filename=\"\(filename)\"" }
            header += "\r\n"
            if let type = part.contentType { header += "Content-Type: \(type)\r\n" }
            header += "\r\n"
            body.append(Data(header.utf8))
            body.append(part.data)
            body.append(Data("\r\n".utf8))
        }
        body.append(Data("--\(boundary)--\r\n".utf8))
        return body
    }
}
