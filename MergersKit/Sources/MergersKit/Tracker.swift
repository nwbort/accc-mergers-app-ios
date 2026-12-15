import Foundation
import Observation

/// What a check found.
public struct SyncResult: Sendable, Hashable {
    /// Every event on every followed merger and in every followed industry, newest first.
    public var events: [TrackedEvent]
    /// Events nobody has been told about yet: these become notifications.
    public var fresh: [TrackedEvent]
    /// Mergers filed since the last check (only with new-filing alerts on).
    public var newFilings: [MergerSummary]
    /// Followed mergers whose file couldn't be read this time.
    public var failed: [String]

    public init(events: [TrackedEvent], fresh: [TrackedEvent], newFilings: [MergerSummary], failed: [String]) {
        self.events = events
        self.fresh = fresh
        self.newFilings = newFilings
        self.failed = failed
    }
}

/// Brings the follow list up to date: the one routine behind both the
/// Following screen and the background check, so they can't disagree.
/// Mirrors the effects in the site's TrackingContext.jsx; a port of the
/// Android app's Tracker.kt.
@MainActor @Observable
public final class Tracker {
    @ObservationIgnored let repo: Repository
    @ObservationIgnored public let store: TrackingStore
    @ObservationIgnored private var running: Task<SyncResult, Never>?

    /// The latest result, for the Following screen.
    public private(set) var last: SyncResult?

    public init(repo: Repository, store: TrackingStore) {
        self.repo = repo
        self.store = store
    }

    /// Follow `id`, with its history marked as already seen. An id with no
    /// file to read is taken to be one not on the register yet (see
    /// `TrackingState.awaiting`); the next check corrects that if it was only
    /// offline.
    public func track(_ id: String) async {
        let known = repo.details[id]?.value
        let detail: MergerDetail? = if let known { known } else { await repo.fetchDetail(id) }
        let existing = detail.map(TrackedEvents.of) ?? []
        store.track(id, existing: existing)
        if detail == nil { store.updateAwaiting(add: [id]) } else { store.updateAwaiting(remove: [id]) }
        if var r = last {
            r.events = TrackedEvents.inboxOrder(r.events + existing)
            last = r
        }
    }

    public func untrack(_ id: String) {
        store.untrack(id)
        if var r = last {
            r.events = r.events.filter { $0.mergerId != id || $0.industryCode != nil }
            last = r
        }
    }

    /// Follow an industry, with what's already in it marked as seen.
    public func trackIndustry(_ code: String, name: String) async {
        let known = repo.divisions[IndustryDivisions.stem(code)]?.value
        let file: IndustryDivisionFile? = if let known { known } else { await repo.fetchDivision(code) }
        // A file without the node is a code with nothing in it: nothing to mark.
        let existing = file.map { f in f.node(code).map(TrackedEvents.industry) ?? [] }
        store.trackIndustry(code, name: name, existing: existing)
        if var r = last {
            r.events = TrackedEvents.inboxOrder(r.events + (existing ?? []))
            last = r
        }
    }

    public func untrackIndustry(_ code: String) {
        store.untrackIndustry(code)
        if var r = last {
            r.events = r.events.filter { $0.industryCode != code }
            last = r
        }
    }

    /// Run a check. Checks queue up rather than overlap.
    @discardableResult
    public func sync() async -> SyncResult {
        let previous = running
        let task = Task { @MainActor in
            _ = await previous?.value
            return await self.run()
        }
        running = task
        return await task.value
    }

    private func run() async -> SyncResult {
        let start = store.state

        // One conditional request that says which files have changed, so an
        // unchanged site costs a single 304. Nil (no manifest yet, or one this
        // version can't read) falls back to fetching everything.
        let manifest = await repo.fetchManifest()

        // Opted in to following every phase 2 matter: pick up any current one
        // not acted on before. Recorded once each, so one the follower later
        // drops stays dropped; its history is marked seen like a manual follow.
        if start.autoTrackPhase2 {
            let current: [String]? = if let manifest { manifest.phase2Current } else { await repo.fetchPhase2Current() }
            if let current {
                let done = store.state.autoTrackedPhase2Ids
                let toRecord = current.filter { !done.contains($0) }
                for id in toRecord where !start.isTracked(id) { await track(id) }
                store.recordAutoTrackedPhase2(toRecord)
            }
        }

        // Fetch every followed merger, then follow any re-filing they point
        // forward to (once per link), and fetch those too, down the chain.
        // A followed id the manifest doesn't have isn't on the register yet:
        // there's no file to ask for, and its arrival is a new id (see Push).
        // Without a manifest, one already known to be waiting that still has
        // no file is taken to be waiting still, not a failure to retry.
        var details: [String: MergerDetail] = [:]
        var failed: [String] = []
        let wasAwaiting = store.state.awaiting
        var awaiting: Set<String> = []
        var pending = store.state.tracked
        var rounds = 0
        while !pending.isEmpty && rounds < 5 {
            rounds += 1
            let published = manifest.map { m in pending.filter { m.mergers[$0] != nil } } ?? pending
            awaiting.formUnion(pending.filter { !published.contains($0) })
            let fetched = await fetchAll(published, manifest)
            for id in published {
                if let m = fetched[id] {
                    details[id] = m
                } else if manifest == nil && wasAwaiting.contains(id) {
                    awaiting.insert(id)
                } else {
                    failed.append(id)
                }
            }
            let links = store.state.autoTrackLinks
            let tracked = store.state.trackedSet
            var newLinks: [String] = []
            var newIds: [String] = []
            for id in published {
                guard let m = fetched[id], let to = TrackedEvents.forwardRefile(m) else { continue }
                let link = "\(m.mergerId)->\(to)"
                if links.contains(link) { continue }
                newLinks.append(link)
                if !tracked.contains(to) && !newIds.contains(to) { newIds.append(to) }
            }
            store.recordAutoTrackLinks(newLinks)
            // Not marked seen: being told the matter was re-filed is the point.
            store.trackQuietly(newIds)
            pending = newIds
        }

        // Arrived (or found to be waiting): the arrival's history is all news,
        // since nothing of it was marked seen when it was followed.
        store.updateAwaiting(add: awaiting, remove: Array(details.keys))
        // And the list, so it shows on the merger list and in the Following screen by name.
        if details.keys.contains(where: wasAwaiting.contains) { _ = await repo.fetchList() }

        let fromIndustries = await industryEvents(manifest)

        let following = store.state
        let ordered = following.tracked.compactMap { details[$0] }
        let events = TrackedEvents.inboxOrder(ordered.flatMap(TrackedEvents.of) + fromIndustries)
        // A re-uploaded document the site re-dated has a new key; carry what was
        // seen or notified under its old one over, so it isn't news again.
        let carried = TrackedEvents.carriedOver(events, seen: store.state.seen, notified: store.state.notified)
        store.markSeen(carried.seen)
        store.markNotified(carried.notified)
        let before = store.state
        // An industry's line that repeats a followed merger's own event, or
        // another followed industry's, is never shown. It's marked read so it
        // doesn't turn up as news later, when the merger or the other industry
        // is unfollowed.
        let shown = Set(TrackedEvents.inbox(events, before).map(\.key))
        store.markSeen(events.filter { !shown.contains($0.key) && !before.seen.contains($0.key) }.map(\.key))
        let state = store.state
        let fresh = events.filter { shown.contains($0.key) && !state.notified.contains($0.key) && !state.seen.contains($0.key) }

        let newFilings = state.notifyNewFilings ? await newFilings(state, manifest) : []

        let result = SyncResult(events: events, fresh: fresh, newFilings: newFilings, failed: failed)
        last = result
        return result
    }

    /// Filings and determinations in every followed industry. Industries under
    /// the one division share a file, so several cost one fetch.
    private func industryEvents(_ manifest: Manifest?) async -> [TrackedEvent] {
        let followed = store.state.industries
        if followed.isEmpty { return [] }
        var stems: [String: String] = [:]
        for ind in followed where stems[IndustryDivisions.stem(ind.code)] == nil {
            stems[IndustryDivisions.stem(ind.code)] = ind.code
        }
        let repo = repo
        let files = await withTaskGroup(of: (String, IndustryDivisionFile?).self) { group in
            for (stem, code) in stems {
                group.addTask { (stem, await repo.division(for: code, manifest: manifest)) }
            }
            var out: [String: IndustryDivisionFile] = [:]
            for await (stem, file) in group { if let file { out[stem] = file } }
            return out
        }
        let pending = store.state.industryBaselinePending
        return followed.flatMap { ind -> [TrackedEvent] in
            guard let file = files[IndustryDivisions.stem(ind.code)] else { return [] }
            let events = file.node(ind.code).map(TrackedEvents.industry) ?? []
            // Followed while offline: what was there already isn't news.
            if pending.contains(ind.code) { store.settleIndustryBaseline(ind.code, keys: events.map(\.key)) }
            return events
        }
    }

    private func fetchAll(_ ids: [String], _ manifest: Manifest?) async -> [String: MergerDetail] {
        let repo = repo
        return await withTaskGroup(of: (String, MergerDetail?).self) { group in
            for id in ids { group.addTask { (id, await repo.detail(for: id, manifest: manifest)) } }
            var out: [String: MergerDetail] = [:]
            for await (id, m) in group { if let m { out[id] = m } }
            return out
        }
    }

    /// Mergers in the list that weren't there last time. The first check after
    /// switching alerts on only records what's there, so it doesn't announce
    /// the whole register.
    ///
    /// With a manifest, its ids say whether anything is new, and the list
    /// (~115 KB) is fetched only when something is, for the names.
    private func newFilings(_ state: TrackingState, _ manifest: Manifest?) async -> [MergerSummary] {
        if let manifest {
            let ids = Set(manifest.mergers.keys)
            let known = store.state.knownIds
            let fresh = ids.subtracting(known)
            if known.isEmpty || fresh.isEmpty {
                if ids != known { store.setKnownIds(ids) }
                return []
            }
            // Not recorded until the names are in hand, so a failed fetch tries again next time.
            guard let list = await repo.fetchList() else { return [] }
            store.setKnownIds(ids)
            return list.filter { fresh.contains($0.mergerId) && !state.isTracked($0.mergerId) }
        }
        guard let list = await repo.fetchList() else { return [] }
        let known = store.state.knownIds
        store.setKnownIds(Set(list.map(\.mergerId)))
        if known.isEmpty { return [] }
        return list.filter { !known.contains($0.mergerId) && !state.isTracked($0.mergerId) }
    }
}
