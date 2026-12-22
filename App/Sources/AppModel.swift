import MergersKit
import Observation
import SwiftUI
import UserNotifications
import WidgetKit

/// A screen pushed onto a tab's stack.
enum Route: Hashable {
    case merger(String)
    case industry(String)
    case party(String)
    case industries
    case digest
    case settings
}

enum AppTab: Hashable {
    case dashboard, mergers, following, search
}

/// The app's look: the phone's setting, or always light or dark.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Where the digest's email signup is up to.
enum SignupState: Equatable {
    case idle, sending
    case sent(address: String, message: String)
    case failed(String)
}

/// The app's state, shared by every screen: the site's data, the follow list,
/// and where each tab is. The counterpart of the Android app's AppViewModel.
@Observable
final class AppModel {
    let repo: Repository
    let store: TrackingStore
    let tracker: Tracker
    let notifier: Notifier
    @ObservationIgnored let signupService: DigestSignup
    @ObservationIgnored let defaults: UserDefaults

    var tab: AppTab = .dashboard {
        didSet { if oldValue != tab { tabChanged(from: oldValue) } }
    }
    var dashboardPath: [Route] = []
    var mergersPath: [Route] = []
    var followingPath: [Route] = []
    var searchPath: [Route] = []

    /// The merger list's search and filters, kept while you go in and out of mergers.
    var filter = ListFilter()
    var searchText = ""
    var syncing = false
    var lastSyncError: String?

    var appearance: Appearance {
        didSet { defaults.set(appearance.rawValue, forKey: "appearance") }
    }

    /// Notifications allowed in Settings (nil until asked).
    var notificationStatus: UNAuthorizationStatus = .notDetermined

    // The weekly digest's email signup.
    var signup: SignupState = .idle
    var signupShown: Bool
    var signupFocus = false
    var digestSection: String?

    /// A page or document showing in Safari's sheet.
    var browsing: IdentifiedURL?

    /// What the Following tab has listed as new while showing, marked read on leaving it.
    @ObservationIgnored private var shownUnread: Set<String> = []

    init(source: DataSource, defaults: UserDefaults, signup: DigestSignup = HTTPDigestSignup()) {
        self.defaults = defaults
        repo = Repository(source: source)
        store = TrackingStore(persistence: DefaultsPersistence(defaults: defaults))
        tracker = Tracker(repo: repo, store: store)
        notifier = Notifier()
        signupService = signup
        appearance = Appearance(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
        signupShown = SignupPrompt(defaults: defaults).shows()
    }

    // MARK: Navigation

    func path(for tab: AppTab) -> Binding<[Route]> {
        Binding(
            get: {
                switch tab {
                case .dashboard: self.dashboardPath
                case .mergers: self.mergersPath
                case .following: self.followingPath
                case .search: self.searchPath
                }
            },
            set: { value in
                switch tab {
                case .dashboard: self.dashboardPath = value
                case .mergers: self.mergersPath = value
                case .following: self.followingPath = value
                case .search: self.searchPath = value
                }
                if tab == .following && !value.isEmpty { self.markShownRead() }
            }
        )
    }

    /// Push `route` on the tab that's showing.
    func open(_ route: Route) {
        path(for: tab).wrappedValue.append(route)
    }

    /// A page in Safari's sheet: documents, and "Open on mergers.fyi".
    func browse(_ url: URL) {
        browsing = IdentifiedURL(url: url)
    }

    func browse(_ string: String?) {
        if let string, let url = URL(string: string) { browse(url) }
    }

    /// A tap on the tab already showing: back to its root.
    func reselect(_ tab: AppTab) {
        path(for: tab).wrappedValue = []
    }

    /// The merger list, showing only matters with `status`.
    func openMergers(status: String? = nil, query: String? = nil) {
        filter = ListFilter(query: query ?? "", status: status)
        mergersPath = []
        tab = .mergers
    }

    /// The search tab, pre-filled with `query` (for Siri / Apple Intelligence in-app search).
    func openSearch(query: String) {
        searchText = query
        searchPath = []
        tab = .search
    }

    func openDigest(section: String? = nil) {
        digestSection = section
        if !signupShown { signupShown = SignupPrompt(defaults: defaults).shows() }
        open(.digest)
    }

    /// Settings' "Weekly email": the digest with its signup at the top, the field focused.
    func openDigestSignup() {
        if case .sent = signup { signup = .idle }
        if case .failed = signup { signup = .idle }
        signupShown = true
        signupFocus = true
        openDigest()
    }

    /// A mergers.fyi link, or the app's own scheme (widgets, notifications).
    /// A web link the app has no screen for opens in Safari's sheet, as the
    /// Android app hands it back to the browser (a sheet doesn't come back here).
    func handle(_ url: URL) {
        guard let link = SiteLink.from(url) else {
            if let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" { browse(url) }
            return
        }
        switch link {
        case let .merger(id): open(.merger(id))
        case let .industry(code): open(.industry(code))
        case let .party(id): open(.party(id))
        case .industries: open(.industries)
        case .mergers: openMergers()
        case .dashboard: tab = .dashboard; dashboardPath = []
        case .following: tab = .following; followingPath = []
        case .search: tab = .search; searchPath = []
        case .settings: open(.settings)
        case let .digest(section): openDigest(section: section)
        }
    }

    // MARK: Following

    var state: TrackingState { store.state }

    func isFollowing(_ id: String) -> Bool { store.state.isTracked(id) }

    /// Follow or unfollow, with the notification prompt on the first follow.
    func toggleFollow(_ id: String) {
        Task {
            if store.state.isTracked(id) {
                tracker.untrack(id)
            } else {
                await tracker.track(id)
                donateFollowMerger(id)
                await askForNotifications()
            }
            followChanged()
        }
    }

    func follow(_ id: String) {
        guard !store.state.isTracked(id) else { return }
        toggleFollow(id)
    }

    func toggleFollowIndustry(_ code: String, name: String) {
        Task {
            if store.state.isIndustryTracked(code) {
                tracker.untrackIndustry(code)
            } else {
                await tracker.trackIndustry(code, name: name)
                let count = repo.industries.value?.industries.first(where: { $0.code == code })?.mergerCount ?? 0
                SystemContext.donateFollowIndustry(code: code, name: name, mergerCount: count)
                await askForNotifications()
            }
            followChanged()
        }
    }

    /// Called by `FollowMergerIntent` / `FollowMergerByNumberIntent` so follow state stays
    /// synced with the live UI without re-donating an intent Siri just ran.
    func followFromIntent(_ id: String) async {
        guard !store.state.isTracked(id) else { return }
        await tracker.track(id)
        followChanged()
    }

    func unfollowFromIntent(_ id: String) {
        guard store.state.isTracked(id) else { return }
        tracker.untrack(id)
        followChanged()
    }

    func followIndustryFromIntent(_ code: String, name: String) async {
        guard !store.state.isIndustryTracked(code) else { return }
        await tracker.trackIndustry(code, name: name)
        followChanged()
    }

    func unfollowIndustryFromIntent(_ code: String) {
        guard store.state.isIndustryTracked(code) else { return }
        tracker.untrackIndustry(code)
        followChanged()
    }

    func setAutoTrackPhase2(_ on: Bool) {
        store.setAutoTrackPhase2(on)
        followChanged()
        if on { Task { await askForNotifications(); await sync() } }
    }

    func setNotifyNewFilings(_ on: Bool) {
        store.setNotifyNewFilings(on)
        followChanged()
        if on { Task { await askForNotifications(); await sync() } }
    }

    /// What follows from a change to what's followed: push topics, the
    /// schedule, the widgets, Spotlight priorities, and App Shortcuts parameters.
    private func followChanged() {
        Push.shared.syncTopics(store.state)
        BackgroundCheck.schedule(state: store.state)
        WidgetCenter.shared.reloadAllTimelines()
        MergersShortcuts.updateAppShortcutParameters()
        updateBadge()
        Task { await indexSystemContent() }
    }

    /// Keeps Spotlight's semantic index in step with the latest merger and industry lists.
    func indexSystemContent() async {
        if let mergers = repo.list.value, !mergers.isEmpty {
            await SpotlightIndexer.shared.indexMergers(mergers, followed: store.state.trackedSet)
        }
        if let entries = repo.industries.value?.industries, !entries.isEmpty {
            await SpotlightIndexer.shared.indexIndustries(entries, followed: store.state.industryCodes)
        }
    }

    private func donateFollowMerger(_ id: String) {
        if let summary = repo.list.value?.first(where: { $0.mergerId == id }) {
            SystemContext.donateFollowMerger(MergerEntity(summary: summary, following: true))
        } else if let detail = repo.details[id]?.value {
            SystemContext.donateFollowMerger(MergerEntity(detail: detail, following: true))
        } else {
            SystemContext.donateFollowMerger(MergerEntity(unlistedId: id, following: true))
        }
    }

    /// The check's result as the Following tab shows it.
    var inbox: [TrackedEvent] {
        Wording.ordered(TrackedEvents.inbox(tracker.last?.events ?? [], store.state))
    }

    /// New since last read: what's happened, not what's due.
    var unread: [TrackedEvent] {
        inbox.filter { !$0.upcoming && !store.state.seen.contains($0.key) }
    }

    /// The Following tab is showing what's unread now: it counts as told, and as read on leaving.
    func followingShown() {
        let keys = unread.map(\.key)
        shownUnread.formUnion(keys)
        store.markNotified(keys.filter { !store.state.notified.contains($0) })
    }

    private func markShownRead() {
        guard !shownUnread.isEmpty else { return }
        store.markSeen(shownUnread)
        shownUnread = []
        updateBadge()
    }

    private func tabChanged(from old: AppTab) {
        if old == .following { markShownRead() }
    }

    func markAllRead() {
        store.markSeen(unread.map(\.key))
        shownUnread = []
        updateBadge()
    }

    /// Pull to refresh on Following: what was new is read, then check.
    func pullFollowing() async {
        markAllRead()
        await sync()
    }

    func sync() async {
        syncing = true
        let r = await tracker.sync()
        syncing = false
        lastSyncError = r.failed.isEmpty ? nil : "Couldn’t check \(r.failed.count == 1 ? r.failed[0] : "\(r.failed.count) mergers")"
        updateBadge()
    }

    func updateBadge() {
        let count = unread.count
        Task { try? await UNUserNotificationCenter.current().setBadgeCount(count) }
    }

    // MARK: Notifications

    func refreshNotificationStatus() async {
        notificationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Asked once, on the first follow, as the site asks for browser notifications.
    func askForNotifications() async {
        await refreshNotificationStatus()
        guard notificationStatus == .notDetermined else { return }
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
        await refreshNotificationStatus()
        if notificationStatus == .authorized { Push.shared.start(state: store.state) }
    }

    /// The background check: sync, then tell the follower what's new.
    func runCheck() async -> Bool {
        guard store.state.wantsChecks else { return true }
        let r = await tracker.sync()
        await refreshNotificationStatus()
        let toPost = TrackedEvents.toNotify(r.fresh, followed: store.state.trackedSet)
        if toPost.isEmpty || notifier.postTracked(toPost, allowed: notificationStatus) {
            store.markNotified(r.fresh.map(\.key))
        }
        let told = Set(toPost.map(\.mergerId))
        _ = notifier.postNewFilings(r.newFilings.filter { !told.contains($0.mergerId) }, allowed: notificationStatus)
        updateBadge()
        WidgetCenter.shared.reloadAllTimelines()
        MergersShortcuts.updateAppShortcutParameters()
        await indexSystemContent()
        return r.failed.isEmpty
    }

    // MARK: The weekly digest's email

    func subscribeToDigest(_ email: String) {
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard HTTPDigestSignup.isValid(address) else {
            signup = .failed("Please enter a valid email address")
            return
        }
        guard signup != .sending else { return }
        signup = .sending
        Task {
            switch await signupService.subscribe(address) {
            case let .sent(message):
                signup = .sent(address: address, message: message)
                SignupPrompt(defaults: defaults).signedUp()
            case let .failed(message):
                signup = .failed(message)
            }
        }
    }

    func dismissDigestSignup() {
        signupShown = false
        if case .sent = signup {} else { SignupPrompt(defaults: defaults).dismiss() }
        if signup != .sending { signup = .idle }
    }

    func resetDigestSignup() { signup = .idle }
}
