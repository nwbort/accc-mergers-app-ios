import Foundation
import Observation

/// A followed industry: its ANZSIC code, and its name for showing before its file loads.
public struct FollowedIndustry: Sendable, Hashable, Codable, Identifiable {
    public var code: String
    public var name: String
    public var id: String { code }

    public init(code: String, name: String) {
        self.code = code
        self.name = name
    }
}

/// What the follower has chosen, and what they've already been told about.
/// The same shape as the site's localStorage keys (TrackingContext.jsx), plus
/// what the background check keeps for itself.
public struct TrackingState: Sendable, Hashable, Codable {
    /// Followed merger ids, oldest first.
    public var tracked: [String] = []
    /// Event keys read in the app.
    public var seen: Set<String> = []
    /// Event keys already posted as a notification (or read before they could be).
    public var notified: Set<String> = []
    /// Follow every matter that reaches phase 2.
    public var autoTrackPhase2: Bool = false
    /// Notify about every new merger filed, followed or not.
    public var notifyNewFilings: Bool = false
    /// Followed industries, oldest first: new filings and determinations in each are news.
    public var industries: [FollowedIndustry] = []
    /// Followed ids that aren't on the register yet: typed in by someone who
    /// knows the number before the ACCC publishes it. Their arrival is the news.
    public var awaiting: Set<String> = []

    // What the check keeps for itself.
    /// "{from}->{to}" re-filings already followed forward, once each.
    public var autoTrackLinks: Set<String> = []
    /// Phase 2 matters already acted on, so one dropped stays dropped.
    public var autoTrackedPhase2Ids: Set<String> = []
    /// Every merger id seen so far; empty until the first check with new-filing alerts on.
    public var knownIds: Set<String> = []
    /// Industries followed while their file couldn't be read: their history is marked seen once it can.
    public var industryBaselinePending: Set<String> = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tracked = c.value(.tracked, [])
        seen = c.value(.seen, [])
        notified = c.value(.notified, [])
        autoTrackPhase2 = c.value(.autoTrackPhase2, false)
        notifyNewFilings = c.value(.notifyNewFilings, false)
        industries = c.value(.industries, [])
        awaiting = c.value(.awaiting, [])
        autoTrackLinks = c.value(.autoTrackLinks, [])
        autoTrackedPhase2Ids = c.value(.autoTrackedPhase2Ids, [])
        knownIds = c.value(.knownIds, [])
        industryBaselinePending = c.value(.industryBaselinePending, [])
    }

    public var trackedSet: Set<String> { Set(tracked) }
    public func isTracked(_ id: String) -> Bool { tracked.contains(id) }

    /// Followed, but not on the register yet.
    public func isAwaiting(_ id: String) -> Bool { awaiting.contains(id) && tracked.contains(id) }

    public var industryCodes: Set<String> { Set(industries.map(\.code)) }
    public func isIndustryTracked(_ code: String) -> Bool { industries.contains { $0.code == code } }

    /// Nothing at all is followed, so there's nothing to check.
    public var followsNothing: Bool { tracked.isEmpty && industries.isEmpty }

    /// Whether a background check has anything to do.
    public var wantsChecks: Bool { !followsNothing || autoTrackPhase2 || notifyNewFilings }
}

/// Where the follow state is kept between launches.
public protocol TrackingPersistence: AnyObject {
    func load() -> TrackingState?
    func save(_ state: TrackingState)
}

/// Keeps it in `UserDefaults` (the app group's, so the widgets can read the
/// follow list), as one JSON value.
public final class DefaultsPersistence: TrackingPersistence {
    public static let key = "tracking.v1"
    let defaults: UserDefaults

    public init(defaults: UserDefaults) { self.defaults = defaults }

    public func load() -> TrackingState? {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(TrackingState.self, from: $0) }
    }

    public func save(_ state: TrackingState) {
        if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: Self.key) }
    }
}

/// Keeps it in memory only, for the tests and previews.
public final class MemoryPersistence: TrackingPersistence {
    public var state: TrackingState?
    public init(_ state: TrackingState? = nil) { self.state = state }
    public func load() -> TrackingState? { state }
    public func save(_ state: TrackingState) { self.state = state }
}

/// The follow state on the phone. Every change is saved at once.
@MainActor @Observable
public final class TrackingStore {
    public private(set) var state: TrackingState
    @ObservationIgnored let persistence: TrackingPersistence

    public init(persistence: TrackingPersistence) {
        self.persistence = persistence
        state = persistence.load() ?? TrackingState()
    }

    private func edit(_ change: (inout TrackingState) -> Void) {
        var s = state
        change(&s)
        guard s != state else { return }
        state = s
        persistence.save(s)
    }

    /// Follow `id`. `existing` are the events it already has: they're marked
    /// seen and notified, so following a matter doesn't announce its history.
    public func track(_ id: String, existing: [TrackedEvent]) {
        edit { s in
            if !s.tracked.contains(id) { s.tracked.append(id) }
            let keys = existing.map(\.key)
            s.seen.formUnion(keys)
            s.notified.formUnion(keys)
        }
    }

    public func untrack(_ id: String) {
        edit { s in
            s.tracked.removeAll { $0 == id }
            s.awaiting.remove(id)
        }
    }

    /// Which followed ids aren't on the register yet: `add` are now known not to be, `remove` now are.
    public func updateAwaiting(add: some Collection<String> = [String](), remove: some Collection<String> = [String]()) {
        guard !add.isEmpty || !remove.isEmpty else { return }
        edit { s in
            s.awaiting.subtract(remove)
            s.awaiting.formUnion(add)
        }
    }

    /// Follow an industry. `existing` are the filings and determinations it
    /// already has, marked seen so following doesn't announce the back
    /// catalogue; nil when its file couldn't be read, in which case that's
    /// done on the first check that can read it.
    public func trackIndustry(_ code: String, name: String, existing: [TrackedEvent]?) {
        edit { s in
            if !s.industries.contains(where: { $0.code == code }) { s.industries.append(FollowedIndustry(code: code, name: name)) }
            if let existing {
                let keys = existing.map(\.key)
                s.seen.formUnion(keys)
                s.notified.formUnion(keys)
            } else {
                s.industryBaselinePending.insert(code)
            }
        }
    }

    public func untrackIndustry(_ code: String) {
        edit { s in
            s.industries.removeAll { $0.code == code }
            s.industryBaselinePending.remove(code)
        }
    }

    /// `code`'s file has now been read: its history so far is `keys`, none of it news.
    public func settleIndustryBaseline(_ code: String, keys: [String]) {
        edit { s in
            s.seen.formUnion(keys)
            s.notified.formUnion(keys)
            s.industryBaselinePending.remove(code)
        }
    }

    /// Follow `ids` without marking anything seen, so their history is news.
    public func trackQuietly(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        edit { s in
            for id in ids where !s.tracked.contains(id) { s.tracked.append(id) }
        }
    }

    public func markSeen(_ keys: some Collection<String>) {
        guard !keys.isEmpty else { return }
        edit { s in
            s.seen.formUnion(keys)
            s.notified.formUnion(keys)
        }
    }

    public func markNotified(_ keys: some Collection<String>) {
        guard !keys.isEmpty else { return }
        edit { s in s.notified.formUnion(keys) }
    }

    public func recordAutoTrackLinks(_ links: [String]) {
        guard !links.isEmpty else { return }
        edit { s in s.autoTrackLinks.formUnion(links) }
    }

    public func recordAutoTrackedPhase2(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        edit { s in s.autoTrackedPhase2Ids.formUnion(ids) }
    }

    public func setAutoTrackPhase2(_ on: Bool) {
        edit { s in s.autoTrackPhase2 = on }
    }

    public func setNotifyNewFilings(_ on: Bool) {
        edit { s in
            // Start from a clean slate, so the first check records the register
            // as it stands rather than announcing all of it.
            if on && !s.notifyNewFilings { s.knownIds = [] }
            s.notifyNewFilings = on
        }
    }

    public func setKnownIds(_ ids: Set<String>) {
        edit { s in s.knownIds = ids }
    }
}
