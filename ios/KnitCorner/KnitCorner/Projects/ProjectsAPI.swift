import Foundation

extension APIClient {
    func projects() async throws -> [ProjectDTO] {
        let response: ProjectsResponse = try await send("GET", "api/projects")
        return response.projects
    }

    func project(id: String) async throws -> ProjectDetailResponse {
        try await send("GET", "api/projects/\(id)")
    }

    /// Returns the new project's id.
    func createProject(_ project: NewProject) async throws -> String {
        struct Created: Decodable { let id: String }
        let created: Created = try await send("POST", "api/projects", body: project)
        return created.id
    }

    func updateProject(id: String, _ patch: FieldPatch) async throws {
        try await sendExpectingOK("PATCH", "api/projects/\(id)", body: patch)
    }

    /// The project's yarn stays in the stash; the server frees it if nothing else is using it.
    func deleteProject(id: String) async throws {
        try await sendExpectingOK("DELETE", "api/projects/\(id)")
    }

    /// Finishing up: take the skeins used out of the stash. Yarn with none left is deleted.
    func useYarn(_ used: [(yarnID: String, skeins: Int)], forProject projectID: String) async throws {
        struct Item: Encodable { let yarnId: String; let skeinsUsed: Int }
        struct Body: Encodable { let yarns: [Item] }
        try await sendExpectingOK("POST", "api/projects/\(projectID)/use-yarn",
                                  body: Body(yarns: used.map { Item(yarnId: $0.yarnID, skeinsUsed: $0.skeins) }))
    }

    func setRowCount(_ rows: Int, forProject id: String) async throws {
        var patch = FieldPatch()
        patch.set("rowCount", .number(rows))
        try await updateProject(id: id, patch)
    }

    func uploadProjectPhoto(_ jpeg: Data, project id: String) async throws {
        try await uploadPhoto(jpeg, to: "api/projects/\(id)/photo")
    }

    func addYarn(_ yarnID: String, toProject projectID: String) async throws {
        struct Body: Encodable { let yarnId: String }
        try await sendExpectingOK("POST", "api/projects/\(projectID)/yarns", body: Body(yarnId: yarnID))
    }

    func removeYarn(_ yarnID: String, fromProject projectID: String) async throws {
        let query = yarnID.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? yarnID
        try await sendExpectingOK("DELETE", "api/projects/\(projectID)/yarns?yarnId=\(query)")
    }
}
