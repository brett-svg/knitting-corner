import Foundation
import PencilKit
import Testing
@testable import KnitCorner

struct KnittingNotesTests {
    private let root = URL.temporaryDirectory.appending(path: "notes-\(UUID().uuidString)")

    @Test func markerAndDrawingsRoundTrip() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let notes = KnittingNotes(projectID: "p1", patternID: "pt1", root: root)
        #expect(notes.marker == nil)
        notes.save(KnittingNotes.Marker(page: 2, y: 0.4))
        #expect(KnittingNotes(projectID: "p1", patternID: "pt1", root: root).marker == .init(page: 2, y: 0.4))

        let stroke = PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: [
            PKStrokePoint(location: .zero, timeOffset: 0, size: CGSize(width: 2, height: 2), opacity: 1, force: 1, azimuth: 0, altitude: 0),
            PKStrokePoint(location: CGPoint(x: 40, y: 40), timeOffset: 0.1, size: CGSize(width: 2, height: 2), opacity: 1, force: 1, azimuth: 0, altitude: 0),
        ], creationDate: .now))
        notes.save(PKDrawing(strokes: [stroke]), page: 0)
        #expect(notes.drawing(page: 0)?.strokes.count == 1)
        #expect(notes.drawing(page: 1) == nil)

        // Clearing a page removes its file.
        notes.save(PKDrawing(), page: 0)
        #expect(notes.drawing(page: 0) == nil)
    }

    @Test func notesBelongToTheProjectsPattern() {
        defer { try? FileManager.default.removeItem(at: root) }
        KnittingNotes(projectID: "p1", patternID: "pt1", root: root).save(KnittingNotes.Marker(page: 1, y: 0.5))
        #expect(KnittingNotes(projectID: "p1", patternID: "pt2", root: root).marker == nil)
    }

    @Test func projectIDsCantEscapeTheFolder() {
        let notes = KnittingNotes(projectID: "../../evil", patternID: "../x", root: URL(filePath: "/r"))
        #expect(notes.folder.deletingLastPathComponent().deletingLastPathComponent().path() == "/r/")
    }
}
