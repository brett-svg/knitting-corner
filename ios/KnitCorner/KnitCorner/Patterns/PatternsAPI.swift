import Foundation

extension APIClient {
    func patterns() async throws -> [PatternDTO] {
        let response: PatternsResponse = try await send("GET", "api/patterns")
        return response.patterns
    }

    func pattern(id: String) async throws -> PatternDTO {
        let response: PatternResponse = try await send("GET", "api/patterns/\(id)")
        return response.pattern
    }

    /// Asks the server's AI to read a pattern PDF's details (name, designer, gauge…).
    func extractPattern(pdf: Data, filename: String) async throws -> ExtractedPattern {
        struct Reply: Decodable { let extracted: ExtractedPattern }
        var form = MultipartForm()
        form.addFile("pdf", filename: filename, contentType: "application/pdf", data: pdf)
        let reply: Reply = try await sendMultipart("api/patterns/extract-from-pdf", form: form)
        return reply.extracted
    }

    /// Creates a pattern, optionally with its PDF and a cover image. Returns the new id.
    func createPattern(_ fields: PatternFields, pdf: Data?, cover: Data?) async throws -> String {
        struct Created: Decodable { let id: String }
        var form = MultipartForm()
        for (key, value) in fields.formValues { form.add(key, value) }
        if let pdf { form.addFile("pdf", filename: "pattern.pdf", contentType: "application/pdf", data: pdf) }
        if let cover { form.addFile("cover", filename: "cover.jpg", contentType: "image/jpeg", data: cover) }
        let created: Created = try await sendMultipart("api/patterns", form: form)
        return created.id
    }

    func updatePattern(id: String, _ patch: FieldPatch) async throws {
        try await sendExpectingOK("PATCH", "api/patterns/\(id)", body: patch)
    }

    func deletePattern(id: String) async throws {
        try await sendExpectingOK("DELETE", "api/patterns/\(id)")
    }
}
