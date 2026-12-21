import Foundation
import Observation

/// A file on its way in: the last copy (if any) while the fresh one loads.
public struct Loaded<T> {
    public var value: T?
    public var loading: Bool = false
    public var error: String?

    public init(value: T? = nil, loading: Bool = false, error: String? = nil) {
        self.value = value
        self.loading = loading
        self.error = error
    }

    /// Nothing to show yet, and still waiting for it.
    public var waiting: Bool { value == nil && (loading || error == nil) }
}

extension Loaded: Sendable where T: Sendable {}

/// The site's data, as the screens and the background check read it. Every
/// screen opens on the copy kept from last time and then refreshes, so the app
/// is instant and still works offline.
@MainActor @Observable
public final class Repository {
    @ObservationIgnored public let source: DataSource

    public var stats = Loaded<Stats>()
    public var upcoming = Loaded<[UpcomingEvent]>()
    /// recent-events.json: what happened on the register over the last two weeks.
    public var recent = Loaded<[RecentEvent]>()
    /// The site's /current-status headline: the last 30 days' decision times.
    public var currentStatus = Loaded<StatusWindow>()
    /// digest.json: last week's weekly digest, the site's /digest ("Catch me up").
    public var digest = Loaded<Digest>()
    public var list = Loaded<[MergerSummary]>()
    public var industries = Loaded<IndustryIndex>()
    public var details: [String: Loaded<MergerDetail>] = [:]
    /// One per division file, shared by every node in it: a page and its breadcrumb cost one fetch.
    public var divisions: [String: Loaded<IndustryDivisionFile>] = [:]
    /// One per party shard, shared by every party in it.
    public var partyShards: [String: Loaded<PartyShardFile>] = [:]

    public static let upcomingPath = "upcoming-events.json"

    public init(source: DataSource) {
        self.source = source
    }

    // MARK: Reading

    /// Decoded off the main thread: list.json is a megabyte.
    nonisolated static func parse<T: Decodable & Sendable>(_ type: T.Type, _ data: Data) async throws -> T {
        try await Task.detached(priority: .userInitiated) { try MergersJSON.decode(T.self, from: data) }.value
    }

    /// Cached copy first (if there is one), then the network.
    private func load<S: Decodable & Sendable, T: Sendable>(
        _ path: String, _ type: S.Type,
        get: () -> Loaded<T>, set: (Loaded<T>) -> Void,
        map: @Sendable (S) throws -> T
    ) async {
        if get().value == nil, let kept = await source.cached(path), let s = try? await Self.parse(S.self, kept), let v = try? map(s) {
            var l = get(); l.value = v; set(l)
        }
        var l = get(); l.loading = true; l.error = nil; set(l)
        do {
            let data = try await source.fetch(path)
            let v = try map(try await Self.parse(S.self, data))
            set(Loaded(value: v))
        } catch {
            var l = get(); l.loading = false; l.error = error.localizedDescription; set(l)
        }
    }

    // MARK: The dashboard

    public func refreshDashboard() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.refreshStats() }
            group.addTask { await self.refreshUpcoming() }
            group.addTask { await self.refreshCurrentStatus() }
            group.addTask { await self.refreshRecent() }
            group.addTask { await self.refreshDigest() }
        }
    }

    public func refreshStats() async {
        await load("stats.json", Stats.self, get: { stats }, set: { stats = $0 }) { $0 }
    }

    public func refreshUpcoming() async {
        await load(Self.upcomingPath, UpcomingEvents.self, get: { upcoming }, set: { upcoming = $0 }) { $0.events }
    }

    public func refreshCurrentStatus() async {
        await load("analysis.json", Analysis.self, get: { currentStatus }, set: { currentStatus = $0 }) { analysis in
            let windows = analysis.currentStatus?.windows ?? []
            guard let w = windows.first(where: { $0.days == 30 }) ?? windows.first else { throw HTTPError(status: 0, path: "analysis.json") }
            return w
        }
    }

    public func refreshRecent() async {
        await load("recent-events.json", RecentEvents.self, get: { recent }, set: { recent = $0 }) { $0.events }
    }

    public func refreshDigest() async {
        await load("digest.json", Digest.self, get: { digest }, set: { digest = $0 }) { $0 }
    }

    public func refreshList() async {
        await load("mergers/list.json", MergerList.self, get: { list }, set: { list = $0 }) { $0.mergers }
    }

    public func refreshIndustries() async {
        await load("industries.json", IndustryIndex.self, get: { industries }, set: { industries = $0 }) { $0 }
    }

    public func detail(_ id: String) -> Loaded<MergerDetail> { details[id] ?? Loaded(loading: true) }

    public func refreshDetail(_ id: String) async {
        await load("mergers/\(id).json", MergerDetail.self, get: { details[id] ?? Loaded() }, set: { details[id] = $0 }) { $0 }
    }

    /// The file holding `code`'s node.
    public func division(_ code: String) -> Loaded<IndustryDivisionFile> {
        divisions[IndustryDivisions.stem(code)] ?? Loaded(loading: true)
    }

    public func refreshDivision(_ code: String) async {
        let stem = IndustryDivisions.stem(code)
        await load(IndustryDivisions.path(code), IndustryDivisionFile.self, get: { divisions[stem] ?? Loaded() }, set: { divisions[stem] = $0 }) { $0 }
    }

    /// The shard file holding party `id`'s record.
    public func partyShard(_ id: String) -> Loaded<PartyShardFile> {
        partyShards[PartyShards.path(id)] ?? Loaded(loading: true)
    }

    public func refreshParty(_ id: String) async {
        let path = PartyShards.path(id)
        await load(path, PartyShardFile.self, get: { partyShards[path] ?? Loaded() }, set: { partyShards[path] = $0 }) { $0 }
    }

    // MARK: The background check

    /// upcoming-events.json from the network (or the last copy), for the widget.
    public func fetchUpcoming() async -> [UpcomingEvent]? {
        guard let data = try? await source.fetch(Self.upcomingPath), let v = try? await Self.parse(UpcomingEvents.self, data) else { return nil }
        upcoming = Loaded(value: v.events)
        return v.events
    }

    /// A merger's detail file straight from the network (or the last copy).
    public func fetchDetail(_ id: String) async -> MergerDetail? {
        guard let data = try? await source.fetch("mergers/\(id).json"), let v = try? await Self.parse(MergerDetail.self, data) else { return nil }
        details[id] = Loaded(value: v)
        return v
    }

    /// The site's manifest, or nil when there isn't a usable one: not deployed
    /// yet, a format this app doesn't know, or the SPA's index.html served in
    /// place of a missing file. Nil means fetch everything.
    public func fetchManifest() async -> Manifest? {
        guard let data = try? await source.fetch(Manifest.path), let m = try? await Self.parse(Manifest.self, data) else { return nil }
        return m.format == Manifest.supportedFormat && !m.mergers.isEmpty ? m : nil
    }

    /// A followed merger for the background check: the copy kept on the phone
    /// when `manifest` says it is still current, otherwise `fetchDetail`.
    public func detail(for id: String, manifest: Manifest?) async -> MergerDetail? {
        if let want = manifest?.mergers[id], let kept = await source.cached("mergers/\(id).json"), ManifestHash.of(kept) == want,
           let v = try? await Self.parse(MergerDetail.self, kept) {
            if details[id]?.value == nil { details[id] = Loaded(value: v) }
            return v
        }
        return await fetchDetail(id)
    }

    /// The division file holding `code`, for the background check: the kept
    /// copy when `manifest` says it is still current, otherwise `fetchDivision`.
    public func division(for code: String, manifest: Manifest?) async -> IndustryDivisionFile? {
        let stem = IndustryDivisions.stem(code)
        if let want = manifest?.industries[stem], let kept = await source.cached(IndustryDivisions.path(code)), ManifestHash.of(kept) == want,
           let v = try? await Self.parse(IndustryDivisionFile.self, kept) {
            if divisions[stem]?.value == nil { divisions[stem] = Loaded(value: v) }
            return v
        }
        return await fetchDivision(code)
    }

    public func fetchDivision(_ code: String) async -> IndustryDivisionFile? {
        guard let data = try? await source.fetch(IndustryDivisions.path(code)),
              let v = try? await Self.parse(IndustryDivisionFile.self, data) else { return nil }
        divisions[IndustryDivisions.stem(code)] = Loaded(value: v)
        return v
    }

    public func fetchList() async -> [MergerSummary]? {
        guard let data = try? await source.fetch("mergers/list.json"), let v = try? await Self.parse(MergerList.self, data) else { return nil }
        list = Loaded(value: v.mergers)
        return v.mergers
    }

    /// Returns the in-memory or cached merger list immediately when available, otherwise fetches it.
    public func cachedOrFetchList() async -> [MergerSummary] {
        if let v = list.value, !v.isEmpty { return v }
        if let data = await source.cached("mergers/list.json"), let v = try? await Self.parse(MergerList.self, data) {
            list = Loaded(value: v.mergers)
            return v.mergers
        }
        return await fetchList() ?? []
    }

    public func fetchIndustries() async -> IndustryIndex? {
        guard let data = try? await source.fetch("industries.json"), let v = try? await Self.parse(IndustryIndex.self, data) else { return nil }
        industries = Loaded(value: v)
        return v
    }

    /// Returns the in-memory or cached industry index immediately when available, otherwise fetches it.
    public func cachedOrFetchIndustries() async -> IndustryIndex? {
        if let v = industries.value { return v }
        if let data = await source.cached("industries.json"), let v = try? await Self.parse(IndustryIndex.self, data) {
            industries = Loaded(value: v)
            return v
        }
        return await fetchIndustries()
    }

    public func fetchStats() async -> Stats? {
        guard let data = try? await source.fetch("stats.json"), let v = try? await Self.parse(Stats.self, data) else { return nil }
        stats = Loaded(value: v)
        return v
    }

    public func fetchCurrentStatus() async -> StatusWindow? {
        guard let data = try? await source.fetch("analysis.json"),
              let analysis = try? await Self.parse(Analysis.self, data)
        else { return nil }
        let windows = analysis.currentStatus?.windows ?? []
        guard let w = windows.first(where: { $0.days == 30 }) ?? windows.first else { return nil }
        currentStatus = Loaded(value: w)
        return w
    }

    public func fetchDigest() async -> Digest? {
        guard let data = try? await source.fetch("digest.json"), let v = try? await Self.parse(Digest.self, data) else { return nil }
        digest = Loaded(value: v)
        return v
    }

    public func fetchRecent() async -> [RecentEvent]? {
        guard let data = try? await source.fetch("recent-events.json"), let v = try? await Self.parse(RecentEvents.self, data) else { return nil }
        recent = Loaded(value: v.events)
        return v.events
    }

    public func fetchPhase2Current() async -> [String]? {
        guard let data = try? await source.fetch("phase2.json"), let v = try? await Self.parse(Phase2Feed.self, data) else { return nil }
        return v.current
    }
}
