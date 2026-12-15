import Foundation
@testable import MergersKit

/// A snapshot of mergers.fyi's data (Resources/data/, the same snapshot the
/// Android app tests against, taken on 6 Nov 2026), served in place of the
/// network. A test can replace a file to play out the site changing.
final class Fixtures: DataSource, @unchecked Sendable {
    /// The copied Resources folder, wherever this platform's bundle layout puts it.
    static let root: URL = {
        let b = Bundle.module
        let candidates = [b.resourceURL, b.bundleURL, b.resourceURL?.appendingPathComponent("Resources"), b.bundleURL.appendingPathComponent("Resources")]
            .compactMap { $0 }
            .flatMap { [$0, $0.appendingPathComponent("Resources")] }
        return candidates.first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("data/stats.json").path) }!
    }()
    static let data = root.appendingPathComponent("data")

    private let lock = NSLock()
    private var overrides: [String: Data] = [:]
    private var kept: [String: Data] = [:]
    private(set) var fetchedPaths: [String] = []
    /// Whether the site serves manifest.json. Off, the check fetches every followed file.
    var serveManifest = true

    static func read(_ path: String) -> Data? { try? Data(contentsOf: data.appendingPathComponent(path)) }

    static func decode<T: Decodable>(_ type: T.Type, _ path: String) throws -> T {
        try MergersJSON.decode(T.self, from: read(path)!)
    }

    /// The snapshot's own date, so "upcoming" means the same thing every run.
    static func pinToday(_ iso: String = "2026-11-06T01:00:00Z") {
        let date = ISO8601DateFormatter().date(from: iso)!
        Dates.now = { date }
    }

    func override(_ path: String, _ text: String) {
        lock.withLock { overrides[path] = Data(text.utf8) }
    }

    func clearFetched() { lock.withLock { fetchedPaths = [] } }

    func file(_ path: String) -> Data? { lock.withLock { overrides[path] } ?? Self.read(path) }

    /// The manifest the site would build from the snapshot as it stands, as data_manifest.py would.
    func manifest() throws -> Data {
        let fm = FileManager.default
        let isId = try NSRegularExpression(pattern: #"^(MN|WA)-\d+\.json$"#)
        func matches(_ s: String) -> Bool { isId.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
        let added = lock.withLock { overrides.keys.filter { $0.hasPrefix("mergers/") }.map { String($0.dropFirst("mergers/".count)) } }
        let names = (try fm.contentsOfDirectory(atPath: Self.data.appendingPathComponent("mergers").path) + added).filter(matches)
        var mergers: [String: String] = [:]
        for n in Set(names) {
            let id = String(n.dropLast(".json".count))
            mergers[id] = ManifestHash.of(file("mergers/\(n)")!)
        }
        var industries: [String: String] = [:]
        for n in try fm.contentsOfDirectory(atPath: Self.data.appendingPathComponent("industries").path) where n.hasSuffix(".json") {
            industries[String(n.dropLast(".json".count))] = ManifestHash.of(file("industries/\(n)")!)
        }
        let phase2 = try MergersJSON.decode(Phase2Feed.self, from: file("phase2.json")!).current
        let m: [String: Any] = ["format": 1, "mergers": mergers, "phase2_current": phase2, "industries": industries]
        return try JSONSerialization.data(withJSONObject: m)
    }

    func fetch(_ path: String) async throws -> Data {
        lock.withLock { fetchedPaths.append(path) }
        let data: Data
        if path == Manifest.path {
            guard serveManifest else { throw HTTPError(status: 404, path: path) }
            data = try manifest()
        } else {
            guard let d = file(path) else { throw HTTPError(status: 404, path: path) }
            data = d
        }
        lock.withLock { kept[path] = data }
        return data
    }

    func cached(_ path: String) async -> Data? { lock.withLock { kept[path] } }
}
