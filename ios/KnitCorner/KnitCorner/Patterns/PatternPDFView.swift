import PDFKit
import SwiftUI

/// Downloaded pattern PDFs, kept in Caches so a pattern opens instantly (and offline) next time.
/// Caches can be cleared by iOS when space is low; the PDF is simply downloaded again.
enum PatternPDFCache {
    private static var folder: URL {
        URL.cachesDirectory.appending(path: "PatternPDFs", directoryHint: .isDirectory)
    }

    static func url(patternID: String) -> URL {
        folder.appending(path: "\(safeName(patternID)).pdf")
    }

    /// Server IDs are UUIDs; keep only letters, digits and dashes so an odd ID can't
    /// point outside the folder (e.g. "../").
    nonisolated static func safeName(_ id: String) -> String {
        let kept = id.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "-" }
        let name = String(String.UnicodeScalarView(kept))
        return name.isEmpty ? "pattern" : name
    }

    static func cached(patternID: String) -> URL? {
        let url = url(patternID: patternID)
        return FileManager.default.fileExists(atPath: url.path()) ? url : nil
    }

    static func store(_ data: Data, patternID: String) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = url(patternID: patternID)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    static func remove(patternID: String) {
        try? FileManager.default.removeItem(at: url(patternID: patternID))
    }

    /// On sign-out: the next person shouldn't see these.
    static func removeAll() {
        try? FileManager.default.removeItem(at: folder)
    }
}

/// A pattern's PDF, full screen, with Share (to print, save to Files, or open in another app).
struct PatternPDFView: View {
    let patternID: String
    let title: String
    /// The server's file path, e.g. `/api/files/…`.
    let path: String

    @Environment(AuthModel.self) private var auth
    @State private var fileURL: URL?
    @State private var errorMessage: String?

    var body: some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let fileURL {
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: fileURL)
                    }
                }
            }
            .task { await load() }
    }

    @ViewBuilder private var content: some View {
        if let fileURL {
            PDFKitView(url: fileURL)
                .ignoresSafeArea(edges: .bottom)
        } else if let errorMessage {
            ContentUnavailableView {
                Label("Couldn't Open the PDF", systemImage: "doc.richtext")
            } description: {
                Text(errorMessage)
            } actions: {
                Button("Try Again") { Task { await load() } }
            }
        } else {
            VStack(spacing: 12) {
                ProgressView()
                Text("Downloading…")
            }
        }
    }

    private func load() async {
        errorMessage = nil
        if let cached = PatternPDFCache.cached(patternID: patternID) {
            fileURL = cached
            return
        }
        do {
            let data = try await auth.api.downloadData(path: path)
            fileURL = try PatternPDFCache.store(data, patternID: patternID)
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }
}

/// PDFKit's viewer, which SwiftUI doesn't have its own version of.
/// `UIViewRepresentable` is how SwiftUI hosts a UIKit view.
struct PDFKitView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url {
            view.document = PDFDocument(url: url)
        }
    }
}
