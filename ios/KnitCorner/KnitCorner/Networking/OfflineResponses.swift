import Foundation

/// The last good reply to each project and pattern GET, saved on the phone so those tabs still
/// open without a signal (yarn has its own SwiftData cache). Wiped on sign-out.
nonisolated struct OfflineResponses: Sendable {
    let folder: URL

    static let shared = OfflineResponses(
        folder: URL.cachesDirectory.appending(path: "OfflineResponses", directoryHint: .isDirectory))

    /// Only these GETs are kept: the lists and details of projects and patterns.
    static func isKept(_ path: String) -> Bool {
        !path.contains("?") && (path == "api/projects" || path == "api/patterns"
            || path.hasPrefix("api/projects/") || path.hasPrefix("api/patterns/"))
    }

    /// "api/projects/abc" → "api_projects_abc.json". Anything but letters, digits and dashes is
    /// dropped, so a path can't point outside the folder.
    func file(for path: String) -> URL {
        let kept = path.replacing("/", with: "_").unicodeScalars.filter {
            CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_"
        }
        return folder.appending(path: String(String.UnicodeScalarView(kept)) + ".json")
    }

    func save(_ data: Data, for path: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file(for: path), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func saved(for path: String) -> Data? {
        try? Data(contentsOf: file(for: path))
    }

    func removeAll() {
        try? FileManager.default.removeItem(at: folder)
    }
}
