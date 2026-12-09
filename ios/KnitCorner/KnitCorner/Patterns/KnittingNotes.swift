import Foundation
import PencilKit

/// A project's notes on its pattern PDF and where its row marker sits, kept on this iPhone
/// (Application Support/KnittingNotes/<project>/). Wiped on sign-out.
nonisolated struct KnittingNotes: Sendable {
    /// The row marker: which page, and how far down it (0 = top, 1 = bottom).
    struct Marker: Codable, Equatable, Sendable {
        var page: Int
        var y: Double
    }

    let folder: URL

    static var root: URL {
        #if DEBUG
        // Sample-data mode keeps its notes apart from a real account's, and starts fresh each launch.
        if CommandLine.arguments.contains("-uiTestSignedIn") {
            return URL.temporaryDirectory.appending(path: "SampleKnittingNotes", directoryHint: .isDirectory)
        }
        #endif
        return URL.applicationSupportDirectory.appending(path: "KnittingNotes", directoryHint: .isDirectory)
    }

    /// Per project and pattern: switching a project to another pattern doesn't put the old notes
    /// on the new PDF.
    init(projectID: String, patternID: String, root: URL = KnittingNotes.root) {
        folder = root
            .appending(path: PatternPDFCache.safeName(projectID), directoryHint: .isDirectory)
            .appending(path: PatternPDFCache.safeName(patternID), directoryHint: .isDirectory)
    }

    static func removeAll() {
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: Drawings, one file per page

    private func drawingFile(page: Int) -> URL { folder.appending(path: "page-\(page).drawing") }

    func drawing(page: Int) -> PKDrawing? {
        guard let data = try? Data(contentsOf: drawingFile(page: page)) else { return nil }
        return try? PKDrawing(data: data)
    }

    func save(_ drawing: PKDrawing, page: Int) {
        let file = drawingFile(page: page)
        if drawing.strokes.isEmpty {
            try? FileManager.default.removeItem(at: file)
            return
        }
        write(drawing.dataRepresentation(), to: file)
    }

    // MARK: Marker

    private var markerFile: URL { folder.appending(path: "marker.json") }

    var marker: Marker? {
        (try? Data(contentsOf: markerFile)).flatMap { try? JSONDecoder().decode(Marker.self, from: $0) }
    }

    func save(_ marker: Marker?) {
        guard let marker, let data = try? JSONEncoder().encode(marker) else {
            try? FileManager.default.removeItem(at: markerFile)
            return
        }
        write(data, to: markerFile)
    }

    private func write(_ data: Data, to file: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
