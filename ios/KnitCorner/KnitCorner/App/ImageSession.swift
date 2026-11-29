import Foundation

/// The `URLSession` every `AsyncImage` uses (installed with `.asyncImageURLSession`).
/// Its large on-disk cache means each yarn photo downloads once, then loads instantly and offline.
enum ImageSession {
    static let shared: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(memoryCapacity: 64 * 1024 * 1024,
                                          diskCapacity: 512 * 1024 * 1024)
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: configuration)
    }()
}
