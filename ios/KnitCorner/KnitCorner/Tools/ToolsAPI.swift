import Foundation

extension APIClient {
    func tools() async throws -> ToolsResponse {
        try await send("GET", "api/tools")
    }

    func addTool(_ tool: NewTool) async throws {
        try await sendExpectingOK("POST", "api/tools", body: tool)
    }

    func setQuantity(_ quantity: Int, of kind: ToolKind, id: String) async throws {
        struct Body: Encodable { let kind: ToolKind; let id: String; let quantity: Int }
        try await sendExpectingOK("PATCH", "api/tools", body: Body(kind: kind, id: id, quantity: quantity))
    }

    func deleteTool(_ kind: ToolKind, id: String) async throws {
        let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? id
        try await sendExpectingOK("DELETE", "api/tools?kind=\(kind.rawValue)&id=\(encoded)")
    }

    // MARK: Bins

    func bins() async throws -> [BinDTO] {
        let response: BinsResponse = try await send("GET", "api/locations")
        return response.locations
    }

    func addBin(named name: String) async throws {
        struct Body: Encodable { let name: String }
        struct Reply: Decodable { let ok: Bool }
        let _: Reply = try await send("POST", "api/locations", body: Body(name: name))
    }

    func renameBin(id: String, to name: String) async throws {
        struct Body: Encodable { let name: String }
        try await sendExpectingOK("PATCH", "api/locations/\(id)", body: Body(name: name))
    }

    /// Yarn filed there stays in the stash, just without a bin.
    func deleteBin(id: String) async throws {
        try await sendExpectingOK("DELETE", "api/locations/\(id)")
    }

    /// A printable PDF of labels for the chosen bins, listing the yarn in each.
    func binLabelsPDF(binIDs: [String]) async throws -> Data {
        struct Body: Encodable { let locationIds: [String] }
        return try await downloadData(posting: Body(locationIds: binIDs), to: "api/labels")
    }
}
