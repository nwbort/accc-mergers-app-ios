import AppIntents
import Foundation
import MergersKit
import SwiftUI
import WidgetKit

// MARK: - Intent Errors

nonisolated enum MergerIntentError: Error, CustomLocalizedStringResourceConvertible {
    case offline(String)
    case invalidMergerNumber(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case let .offline(what): "Couldn’t load \(what). Check your connection and try again."
        case let .invalidMergerNumber(text): "“\(text)” doesn’t look like an ACCC merger number (for example MN-01068 or WA-01087)."
        }
    }
}

// MARK: - System Search Schema (Siri & Apple Intelligence in-app search)

/// Lets Siri, Spotlight ("Show more results in mergers.fyi") and Apple Intelligence
/// search directly inside mergers.fyi.
@AppIntent(schema: .system.search)
struct SearchMergersIntent: ShowInAppSearchResultsIntent {
    nonisolated static let title: LocalizedStringResource = "Search Mergers"
    nonisolated static let description = IntentDescription(
        "Searches mergers, parties, industries, and ACCC merger numbers in mergers.fyi.",
        categoryName: "Search"
    )
    nonisolated static var searchScopes: [StringSearchScope] { [.general] }

    var criteria: StringSearchCriteria

    nonisolated init() {
        self.criteria = StringSearchCriteria(term: "")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let query = criteria.term.trimmingCharacters(in: .whitespacesAndNewlines)
        if let model = IntentData.liveModel {
            model.openSearch(query: query)
        } else {
            IntentNavigation.open(SiteLink.search.appURL)
        }
        return .result()
    }
}

// MARK: - Open Intents (Spotlight results, Siri navigation, Shortcuts)

/// Opens a specific merger in mergers.fyi. Also powers tapping a merger in Spotlight.
struct OpenMergerIntent: OpenIntent {
    nonisolated static let title: LocalizedStringResource = "Open Merger"
    nonisolated static let description = IntentDescription(
        "Opens a merger’s detail page in mergers.fyi.",
        categoryName: "Mergers"
    )
    nonisolated static let openAppWhenRun: Bool = true

    @Parameter(title: "Merger", requestValueDialog: "Which merger would you like to open?")
    var target: MergerEntity

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$target)")
    }

    nonisolated init() {}

    nonisolated init(target: MergerEntity) {
        self.target = target
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentNavigation.open(SiteLink.merger(target.id).appURL)
        return .result()
    }
}

/// Opens a specific ANZSIC industry in mergers.fyi. Also powers tapping an industry in Spotlight.
struct OpenIndustryIntent: OpenIntent {
    nonisolated static let title: LocalizedStringResource = "Open Industry"
    nonisolated static let description = IntentDescription(
        "Opens an ANZSIC industry page in mergers.fyi.",
        categoryName: "Industries"
    )
    nonisolated static let openAppWhenRun: Bool = true

    @Parameter(title: "Industry", requestValueDialog: "Which industry would you like to open?")
    var target: IndustryEntity

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$target)")
    }

    nonisolated init() {}

    nonisolated init(target: IndustryEntity) {
        self.target = target
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentNavigation.open(SiteLink.industry(target.id).appURL)
        return .result()
    }
}

// MARK: - Information & AI-Ready Intents (run in background; return value + dialog + snippet)

/// Fetches live status, dates and next deadline for any ACCC merger without opening the app.
struct GetMergerStatusIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Get Merger Status"
    nonisolated static let description = IntentDescription(
        "Checks the current ACCC status, stage, key dates, and next deadline for a merger.",
        categoryName: "Mergers",
        searchKeywords: ["ACCC", "merger", "status", "determination", "waiver", "phase 2"]
    )
    nonisolated static let openAppWhenRun: Bool = false

    @Parameter(title: "Merger", requestValueDialog: "Which merger would you like to check?")
    var merger: MergerEntity

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Get status of \(\.$merger)")
    }

    nonisolated init() {}

    nonisolated init(merger: MergerEntity) {
        self.merger = merger
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<MergerEntity> & ProvidesDialog & ShowsSnippetView {
        let repo = IntentData.repository()
        let following = IntentData.trackingState().isTracked(merger.id)

        if let detail = await repo.fetchDetail(merger.id) {
            let entity = MergerEntity(detail: detail, following: following)
            let dialog = Briefs.mergerStatusSpoken(detail, following: following)
            let nextEvent = TrackedEvents.upcoming(detail).first.map { e in
                let when = Dates.span(e.date, e.endDate) ?? Dates.format(e.date) ?? ""
                return when.isEmpty ? e.title : "\(e.title) · \(when)"
            }
            let excerpt = Digests.firstParagraph(detail.mergerDescription)
            return .result(
                value: entity,
                dialog: IntentDialog("\(dialog)"),
                view: MergerStatusSnippetView(
                    snapshot: entity.snapshot,
                    nextEvent: nextEvent,
                    descriptionExcerpt: excerpt
                )
            )
        }

        // Unlisted or offline: fall back to the snapshot we already resolved.
        let snapshot = merger.snapshot
        let dialog = "\(snapshot.name) (\(snapshot.id)) — \(snapshot.status)."
        return .result(
            value: merger,
            dialog: IntentDialog("\(dialog)"),
            view: MergerStatusSnippetView(snapshot: snapshot, nextEvent: nil, descriptionExcerpt: nil)
        )
    }
}

/// Returns a complete plain-text brief (status, dates, parties, description, ACCC reasons and timeline)
/// tailored for Shortcuts automations, Notes, Mail, and Apple Intelligence "Use Model" actions.
struct GetMergerBriefIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Get Merger Brief"
    nonisolated static let description = IntentDescription(
        "Returns a detailed text brief of a merger, including status, key dates, parties, description, ACCC reasons, and recent timeline events.",
        categoryName: "Mergers",
        searchKeywords: ["brief", "summary", "reasons", "ACCC", "AI", "report"]
    )
    nonisolated static let openAppWhenRun: Bool = false

    @Parameter(title: "Merger", requestValueDialog: "Which merger would you like a brief for?")
    var merger: MergerEntity

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Get brief for \(\.$merger)")
    }

    nonisolated init() {}

    nonisolated init(merger: MergerEntity) {
        self.merger = merger
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog & ShowsSnippetView {
        let repo = IntentData.repository()
        let following = IntentData.trackingState().isTracked(merger.id)
        guard let detail = await repo.fetchDetail(merger.id) else {
            let fallback = merger.snapshot.transferText
            return .result(
                value: fallback,
                dialog: IntentDialog("\(merger.snapshot.name) (\(merger.id)) — \(merger.snapshot.status)."),
                view: MergerStatusSnippetView(snapshot: merger.snapshot, nextEvent: nil, descriptionExcerpt: nil)
            )
        }
        let brief = Briefs.mergerBrief(detail, following: following)
        let spoken = Briefs.mergerStatusSpoken(detail, following: following)
        let entity = MergerEntity(detail: detail, following: following)
        return .result(
            value: brief,
            dialog: IntentDialog("\(spoken)"),
            view: MergerStatusSnippetView(
                snapshot: entity.snapshot,
                nextEvent: nil,
                descriptionExcerpt: Digests.firstParagraph(detail.mergerDescription)
            )
        )
    }
}

/// Lists upcoming ACCC determinations, consultations, competition concerns notices and Tribunal/Court hearings.
struct GetUpcomingDeadlinesIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Get Upcoming Deadlines"
    nonisolated static let description = IntentDescription(
        "Gets determinations, consultations, competition concerns notices, and hearings coming up on the ACCC merger register.",
        categoryName: "Deadlines",
        searchKeywords: ["coming up", "upcoming", "deadlines", "determinations", "consultations", "hearings"]
    )
    nonisolated static let openAppWhenRun: Bool = false

    @Parameter(title: "Only mergers I follow", default: false)
    var followedOnly: Bool

    @Parameter(title: "Within days", default: 14, inclusiveRange: (1, 180))
    var days: Int

    @Parameter(title: "Kind of date")
    var kind: DateKind?

    nonisolated static var parameterSummary: some ParameterSummary {
        When(\.$followedOnly, .equalTo, true) {
            Summary("Get upcoming \(\.$kind) dates for followed mergers in the next \(\.$days) days")
        } otherwise: {
            Summary("Get upcoming \(\.$kind) dates in the next \(\.$days) days")
        }
    }

    nonisolated init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[UpcomingEventEntity]> & ProvidesDialog & ShowsSnippetView {
        let repo = IntentData.repository()
        guard let all = await repo.fetchUpcoming() ?? repo.upcoming.value else {
            throw MergerIntentError.offline("upcoming dates")
        }
        let followed = IntentData.trackingState().trackedSet
        let events = Briefs.upcomingEvents(
            all,
            followedOnly: followedOnly,
            followed: followed,
            days: days,
            kind: kind?.kind
        )
        let entities = events.map { UpcomingEventEntity(event: $0, following: followed.contains($0.mergerId)) }
        let dialog = Briefs.upcomingSpoken(events, followedOnly: followedOnly, days: days)
        return .result(
            value: entities,
            dialog: IntentDialog("\(dialog)"),
            view: UpcomingDeadlinesSnippetView(events: events, followedOnly: followedOnly)
        )
    }
}

/// "Catch me up": returns last week's ACCC mergers digest summary.
struct GetWeeklyDigestIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Catch Me Up"
    nonisolated static let description = IntentDescription(
        "Gets the weekly ACCC mergers digest: new filings, cleared deals, Phase 2 referrals, declined deals, and ongoing reviews.",
        categoryName: "Digest",
        searchKeywords: ["weekly", "digest", "catch me up", "news", "summary", "ACCC"]
    )
    nonisolated static let openAppWhenRun: Bool = false

    nonisolated init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog & ShowsSnippetView {
        let repo = IntentData.repository()
        guard let digest = await repo.fetchDigest() ?? repo.digest.value else {
            throw MergerIntentError.offline("the weekly digest")
        }
        return .result(
            value: Briefs.digestBrief(digest),
            dialog: IntentDialog("\(Briefs.digestSpoken(digest))"),
            view: DigestSnippetView(digest: digest)
        )
    }
}

/// Returns current register totals (under assessment, notified, waivers) and 30-day ACCC decision times.
struct GetRegisterStatsIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Get Merger Register Stats"
    nonisolated static let description = IntentDescription(
        "Gets how many mergers are under assessment and the ACCC’s recent 30-day decision times for Phase 1 notifications and waivers.",
        categoryName: "Register",
        searchKeywords: ["stats", "statistics", "how many", "under assessment", "decision times", "speed"]
    )
    nonisolated static let openAppWhenRun: Bool = false

    nonisolated init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog & ShowsSnippetView {
        let repo = IntentData.repository()
        async let statsFetch = repo.fetchStats()
        async let windowFetch = repo.fetchCurrentStatus()
        let stats = await statsFetch ?? repo.stats.value
        let window = await windowFetch ?? repo.currentStatus.value
        guard let stats else {
            throw MergerIntentError.offline("register statistics")
        }
        return .result(
            value: Briefs.statsBrief(stats, window: window),
            dialog: IntentDialog("\(Briefs.statsSpoken(stats, window: window))"),
            view: RegisterStatsSnippetView(stats: stats, window: window)
        )
    }
}

/// Returns notable register events from the last two weeks (determinations, referrals, concerns, appeals, undertakings).
struct GetRecentActivityIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Get Recent Merger Activity"
    nonisolated static let description = IntentDescription(
        "Gets notable events on the ACCC merger register over the last two weeks.",
        categoryName: "Register",
        searchKeywords: ["recent", "activity", "latest", "news", "events", "ACCC"]
    )
    nonisolated static let openAppWhenRun: Bool = false

    @Parameter(title: "Maximum results", default: 10, inclusiveRange: (1, 30))
    var limit: Int

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Get up to \(\.$limit) recent merger events")
    }

    nonisolated init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[MergerEntity]> & ProvidesDialog & ShowsSnippetView {
        let repo = IntentData.repository()
        guard let raw = await repo.fetchRecent() ?? repo.recent.value else {
            throw MergerIntentError.offline("recent activity")
        }
        let notable = Array(RecentEventDays.of(raw).flatMap(\.events).prefix(limit))
        let listContext = await IntentData.loadList()
        let byId = Dictionary(uniqueKeysWithValues: listContext.mergers.map { ($0.mergerId, $0) })
        var seen: Set<String> = []
        let entities: [MergerEntity] = notable.compactMap { e in
            guard seen.insert(e.mergerId).inserted else { return nil }
            if let summary = byId[e.mergerId] {
                return MergerEntity(summary: summary, following: listContext.followed.contains(e.mergerId))
            }
            return nil
        }
        return .result(
            value: entities,
            dialog: IntentDialog("\(Briefs.recentActivitySpoken(raw))"),
            view: RecentActivitySnippetView(events: notable)
        )
    }
}

/// Syncs all followed mergers and industries right now and reports unread updates and the next deadline.
struct CheckFollowedUpdatesIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Check Followed Mergers"
    nonisolated static let description = IntentDescription(
        "Checks your followed mergers and industries for new updates and upcoming deadlines.",
        categoryName: "Following",
        searchKeywords: ["following", "tracked", "updates", "check", "news", "alerts"]
    )
    nonisolated static let openAppWhenRun: Bool = false

    nonisolated init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[String]> & ProvidesDialog & ShowsSnippetView {
        let unread: [TrackedEvent]
        let upcoming: [TrackedEvent]
        let state: TrackingState

        if let model = IntentData.liveModel {
            await model.sync()
            state = model.state
            unread = model.unread
            upcoming = model.inbox.filter(\.upcoming)
            WidgetCenter.shared.reloadAllTimelines()
        } else {
            let repo = Repository(source: SharedContainer.dataSource())
            let store = TrackingStore(persistence: DefaultsPersistence(defaults: SharedContainer.defaults))
            let tracker = Tracker(repo: repo, store: store)
            let result = await tracker.sync()
            state = store.state
            let inbox = Wording.ordered(TrackedEvents.inbox(result.events, state))
            unread = inbox.filter { !$0.upcoming && !state.seen.contains($0.key) }
            upcoming = inbox.filter(\.upcoming)
            WidgetCenter.shared.reloadAllTimelines()
        }

        let lines = unread.map { "\($0.mergerName) (\($0.mergerId)): \(Wording.line($0))" }
        let dialog = Briefs.followedUpdatesSpoken(
            unread: unread,
            upcoming: upcoming,
            trackedCount: state.tracked.count,
            industryCount: state.industries.count
        )
        return .result(
            value: lines,
            dialog: IntentDialog("\(dialog)"),
            view: FollowedUpdatesSnippetView(
                unread: unread,
                upcoming: upcoming,
                trackedCount: state.tracked.count,
                industryCount: state.industries.count
            )
        )
    }
}

/// Returns all mergers the user is currently following as `MergerEntity` values for Shortcuts workflows.
struct GetFollowedMergersIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Get Followed Mergers"
    nonisolated static let description = IntentDescription(
        "Returns the list of mergers you are currently following.",
        categoryName: "Following",
        searchKeywords: ["following", "watchlist", "tracked", "bookmarks"]
    )
    nonisolated static let openAppWhenRun: Bool = false

    nonisolated init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[MergerEntity]> & ProvidesDialog & ShowsSnippetView {
        let context = await IntentData.loadList()
        let byId = Dictionary(uniqueKeysWithValues: context.mergers.map { ($0.mergerId, $0) })
        let entities: [MergerEntity] = context.state.tracked.reversed().map { id in
            if let summary = byId[id] {
                return MergerEntity(summary: summary, following: true)
            }
            return MergerEntity(unlistedId: id, following: true)
        }
        let dialog: String
        if entities.isEmpty {
            dialog = "You aren’t following any mergers yet."
        } else {
            let names = entities.prefix(3).map(\.snapshot.name).joined(separator: ", ")
            let extra = entities.count > 3 ? " and \(entities.count - 3) more" : ""
            dialog = "You’re following \(entities.count) \(entities.count == 1 ? "merger" : "mergers"): \(names)\(extra)."
        }
        return .result(
            value: entities,
            dialog: IntentDialog("\(dialog)"),
            view: FollowedListSnippetView(mergers: entities.map(\.snapshot))
        )
    }
}

// MARK: - Follow / Unfollow Action Intents

/// Follows a merger to get updates and notifications.
struct FollowMergerIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Follow Merger"
    nonisolated static let description = IntentDescription(
        "Follows an ACCC merger so you hear when something happens.",
        categoryName: "Following",
        searchKeywords: ["follow", "track", "bookmark", "watch"]
    )
    nonisolated static let openAppWhenRun: Bool = false

    @Parameter(title: "Merger", requestValueDialog: "Which merger would you like to follow?")
    var merger: MergerEntity

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Follow \(\.$merger)")
    }

    nonisolated init() {}

    nonisolated init(merger: MergerEntity) {
        self.merger = merger
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<MergerEntity> & ProvidesDialog & ShowsSnippetView {
        let already = IntentData.trackingState().isTracked(merger.id)
        if !already {
            await IntentFollowHelper.followMerger(merger.id)
        }
        var updated = merger.snapshot
        updated.isFollowing = true
        let entity = MergerEntity(snapshot: updated)
        let dialog = already
            ? "You’re already following \(updated.name)."
            : "Now following \(updated.name) (\(updated.id))."
        return .result(
            value: entity,
            dialog: IntentDialog("\(dialog)"),
            view: MergerStatusSnippetView(snapshot: updated, nextEvent: nil, descriptionExcerpt: nil)
        )
    }
}

/// Unfollows a merger.
struct UnfollowMergerIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Unfollow Merger"
    nonisolated static let description = IntentDescription(
        "Stops following an ACCC merger.",
        categoryName: "Following",
        searchKeywords: ["unfollow", "untrack", "remove", "stop following"]
    )
    nonisolated static let openAppWhenRun: Bool = false

    @Parameter(title: "Merger", requestValueDialog: "Which merger would you like to unfollow?")
    var merger: MergerEntity

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Unfollow \(\.$merger)")
    }

    nonisolated init() {}

    nonisolated init(merger: MergerEntity) {
        self.merger = merger
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let wasFollowing = IntentData.trackingState().isTracked(merger.id)
        if wasFollowing {
            await IntentFollowHelper.unfollowMerger(merger.id)
        }
        let dialog = wasFollowing
            ? "Unfollowed \(merger.snapshot.name)."
            : "You weren’t following \(merger.snapshot.name)."
        return .result(dialog: IntentDialog("\(dialog)"))
    }
}

/// Follows a merger by its ACCC number (e.g. MN-01068 or WA-01087), even before the ACCC publishes it.
struct FollowMergerByNumberIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Follow Merger by Number"
    nonisolated static let description = IntentDescription(
        "Follows an ACCC merger number like MN-01068 or WA-01087 — even if the ACCC hasn’t published it yet.",
        categoryName: "Following",
        searchKeywords: ["follow", "number", "MN", "WA", "await"]
    )
    nonisolated static let openAppWhenRun: Bool = false

    @Parameter(title: "Merger number", requestValueDialog: "What is the ACCC merger number?")
    var mergerNumber: String

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Follow merger number \(\.$mergerNumber)")
    }

    nonisolated init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<MergerEntity> & ProvidesDialog {
        guard let id = MergerIds.parse(mergerNumber) else {
            throw MergerIntentError.invalidMergerNumber(mergerNumber)
        }
        await IntentFollowHelper.followMerger(id)
        let repo = IntentData.repository()
        if let detail = await repo.fetchDetail(id) {
            let entity = MergerEntity(detail: detail, following: true)
            return .result(
                value: entity,
                dialog: "Now following \(detail.mergerName) (\(id))."
            )
        }
        let entity = MergerEntity(unlistedId: id, following: true)
        return .result(
            value: entity,
            dialog: "Now following \(id). You’ll be told as soon as the ACCC publishes it."
        )
    }
}

/// Follows an ANZSIC industry to hear about new filings and determinations in that sector.
struct FollowIndustryIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Follow Industry"
    nonisolated static let description = IntentDescription(
        "Follows an ANZSIC industry so you hear about new merger filings and determinations in it.",
        categoryName: "Industries",
        searchKeywords: ["follow", "industry", "ANZSIC", "sector"]
    )
    nonisolated static let openAppWhenRun: Bool = false

    @Parameter(title: "Industry", requestValueDialog: "Which industry would you like to follow?")
    var industry: IndustryEntity

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Follow \(\.$industry)")
    }

    nonisolated init() {}

    nonisolated init(industry: IndustryEntity) {
        self.industry = industry
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<IndustryEntity> & ProvidesDialog {
        let already = IntentData.trackingState().isIndustryTracked(industry.id)
        if !already {
            await IntentFollowHelper.followIndustry(code: industry.id, name: industry.snapshot.name)
        }
        var updated = industry.snapshot
        updated.isFollowing = true
        let dialog = already
            ? "You’re already following \(updated.name)."
            : "Now following \(updated.name) (ANZSIC \(updated.code))."
        return .result(value: IndustryEntity(snapshot: updated), dialog: IntentDialog("\(dialog)"))
    }
}

/// Stops following an ANZSIC industry.
struct UnfollowIndustryIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Unfollow Industry"
    nonisolated static let description = IntentDescription(
        "Stops following an ANZSIC industry.",
        categoryName: "Industries",
        searchKeywords: ["unfollow", "industry", "ANZSIC"]
    )
    nonisolated static let openAppWhenRun: Bool = false

    @Parameter(title: "Industry", requestValueDialog: "Which industry would you like to unfollow?")
    var industry: IndustryEntity

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Unfollow \(\.$industry)")
    }

    nonisolated init() {}

    nonisolated init(industry: IndustryEntity) {
        self.industry = industry
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let wasFollowing = IntentData.trackingState().isIndustryTracked(industry.id)
        if wasFollowing {
            await IntentFollowHelper.unfollowIndustry(code: industry.id)
        }
        let dialog = wasFollowing
            ? "Unfollowed \(industry.snapshot.name)."
            : "You weren’t following \(industry.snapshot.name)."
        return .result(dialog: IntentDialog("\(dialog)"))
    }
}

// MARK: - Follow Persistence Bridge (works both when the app is live and in background intent runs)

@MainActor
private enum IntentFollowHelper {
    static func followMerger(_ id: String) async {
        if let model = IntentData.liveModel {
            await model.followFromIntent(id)
            return
        }
        let repo = Repository(source: SharedContainer.dataSource())
        let store = TrackingStore(persistence: DefaultsPersistence(defaults: SharedContainer.defaults))
        let tracker = Tracker(repo: repo, store: store)
        await tracker.track(id)
        WidgetCenter.shared.reloadAllTimelines()
        MergersShortcuts.updateAppShortcutParameters()
    }

    static func unfollowMerger(_ id: String) async {
        if let model = IntentData.liveModel {
            model.unfollowFromIntent(id)
            return
        }
        let repo = Repository(source: SharedContainer.dataSource())
        let store = TrackingStore(persistence: DefaultsPersistence(defaults: SharedContainer.defaults))
        let tracker = Tracker(repo: repo, store: store)
        tracker.untrack(id)
        WidgetCenter.shared.reloadAllTimelines()
        MergersShortcuts.updateAppShortcutParameters()
    }

    static func followIndustry(code: String, name: String) async {
        if let model = IntentData.liveModel {
            await model.followIndustryFromIntent(code, name: name)
            return
        }
        let repo = Repository(source: SharedContainer.dataSource())
        let store = TrackingStore(persistence: DefaultsPersistence(defaults: SharedContainer.defaults))
        let tracker = Tracker(repo: repo, store: store)
        await tracker.trackIndustry(code, name: name)
        WidgetCenter.shared.reloadAllTimelines()
        MergersShortcuts.updateAppShortcutParameters()
    }

    static func unfollowIndustry(code: String) async {
        if let model = IntentData.liveModel {
            model.unfollowIndustryFromIntent(code)
            return
        }
        let repo = Repository(source: SharedContainer.dataSource())
        let store = TrackingStore(persistence: DefaultsPersistence(defaults: SharedContainer.defaults))
        let tracker = Tracker(repo: repo, store: store)
        tracker.untrackIndustry(code)
        WidgetCenter.shared.reloadAllTimelines()
        MergersShortcuts.updateAppShortcutParameters()
    }
}
