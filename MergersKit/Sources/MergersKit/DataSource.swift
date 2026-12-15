import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Reads one of the site's JSON files by its path under /data/.
public protocol DataSource: Sendable {
    /// The freshest copy: the network, falling back to the last copy kept.
    func fetch(_ path: String) async throws -> Data
    /// The last copy kept on the phone, without touching the network.
    func cached(_ path: String) async -> Data?
}

public struct HTTPError: Error, LocalizedError, Sendable {
    public var status: Int
    public var path: String
    public var errorDescription: String? { "HTTP \(status) for \(path)" }
}

/// mergers.fyi over HTTPS, keeping each file on disk with its ETag. Cloudflare
/// answers a matching If-None-Match with an empty 304, so checking a followed
/// merger that hasn't moved costs a few hundred bytes, which is what makes
/// the background check cheap.
public final class HTTPDataSource: DataSource {
    let cacheDir: URL
    let base: String
    let session: URLSession
    let userAgent: String

    public init(cacheDir: URL, base: String = "\(site)/data/", userAgent: String = "mergers.fyi-ios") {
        self.cacheDir = cacheDir
        self.base = base
        self.userAgent = userAgent
        let config = URLSessionConfiguration.default
        // The ETags are ours to keep: a shared cache would answer for the
        // server and hide the 304 that says nothing changed.
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        session = URLSession(configuration: config)
    }

    private func bodyURL(_ path: String) -> URL { cacheDir.appendingPathComponent(path) }
    private func etagURL(_ path: String) -> URL { cacheDir.appendingPathComponent(path + ".etag") }

    public func cached(_ path: String) async -> Data? {
        try? Data(contentsOf: bodyURL(path))
    }

    public func fetch(_ path: String) async throws -> Data {
        let body = bodyURL(path)
        let kept = try? Data(contentsOf: body)
        guard let url = URL(string: base + path) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if kept != nil, let etag = try? String(contentsOf: etagURL(path), encoding: .utf8) {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        do {
            let (data, response) = try await Self.load(request, session: session)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            switch status {
            case 304:
                if let kept { return kept }
                throw HTTPError(status: status, path: path)
            case 200:
                try? FileManager.default.createDirectory(at: body.deletingLastPathComponent(), withIntermediateDirectories: true)
                // Atomic, so a killed process never leaves half a file.
                try? data.write(to: body, options: .atomic)
                if let etag = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "ETag") {
                    try? Data(etag.utf8).write(to: etagURL(path), options: .atomic)
                } else {
                    try? FileManager.default.removeItem(at: etagURL(path))
                }
                return data
            default:
                throw HTTPError(status: status, path: path)
            }
        } catch {
            // Offline, or the site is down: the last copy is better than nothing.
            if let kept { return kept }
            throw error
        }
    }

    static func load(_ request: URLRequest, session: URLSession = .shared) async throws -> (Data, URLResponse) {
        try await withCheckedThrowingContinuation { cont in
            session.dataTask(with: request) { data, response, error in
                if let error {
                    cont.resume(throwing: error)
                } else if let response {
                    cont.resume(returning: (data ?? Data(), response))
                } else {
                    cont.resume(throwing: URLError(.badServerResponse))
                }
            }.resume()
        }
    }
}

/// Files from a folder on disk, as if they were the site: for the tests, and
/// for screenshots against a fixed snapshot.
public struct FolderDataSource: DataSource {
    let root: URL
    public init(root: URL) { self.root = root }

    public func fetch(_ path: String) async throws -> Data {
        do { return try Data(contentsOf: root.appendingPathComponent(path)) } catch { throw HTTPError(status: 404, path: path) }
    }

    public func cached(_ path: String) async -> Data? { try? Data(contentsOf: root.appendingPathComponent(path)) }
}
