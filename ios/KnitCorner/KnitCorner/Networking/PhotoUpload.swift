import Foundation

extension APIClient {
    /// Replaces a yarn's photo. The server deletes the old one.
    func uploadYarnPhoto(_ jpeg: Data, yarn id: String) async throws {
        try await uploadPhoto(jpeg, to: "api/yarns/\(id)/photo")
    }

    func uploadPhoto(_ jpeg: Data, to path: String) async throws {
        struct Reply: Decodable { let ok: Bool }
        var form = MultipartForm()
        form.addFile("photo", filename: "photo.jpg", contentType: "image/jpeg", data: jpeg)
        let _: Reply = try await sendMultipart(path, form: form)
    }
}
