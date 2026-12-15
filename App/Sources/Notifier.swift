import MergersKit
import UserNotifications

/// Posts what the check found, as the Android app's Notifier does: one
/// notification per followed merger (its events as lines), one per followed
/// industry, and one per new filing. Each replaces the last of its kind, and
/// they're threaded so Notification Centre groups them.
struct Notifier {
    static func canPost(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }

    /// "Phase 1: Approved", or with more, a line each, up to six.
    static func body(_ events: [TrackedEvent]) -> String {
        let lines = Wording.ordered(events).map(Wording.short)
        let shown = lines.prefix(6).joined(separator: "\n")
        return lines.count > 6 ? "\(shown)\n+\(lines.count - 6) more" : shown
    }

    /// Returns false when notifications are off, so the caller knows nothing was shown.
    func postTracked(_ fresh: [TrackedEvent], allowed: UNAuthorizationStatus) -> Bool {
        guard !fresh.isEmpty, Self.canPost(allowed) else { return false }
        let byMerger = Dictionary(grouping: fresh.filter { $0.industryCode == nil }, by: \.mergerId)
        for (id, events) in byMerger {
            post(
                id: "merger-\(id)", thread: "mergers", title: events[0].mergerName, subtitle: id,
                body: Self.body(events), link: SiteLink.merger(id).appURL
            )
        }
        let byIndustry = Dictionary(grouping: fresh.filter { $0.industryCode != nil }, by: { $0.industryCode ?? "" })
        for (code, events) in byIndustry {
            post(
                id: "industry-\(code)", thread: "industries", title: events[0].industryName ?? code,
                subtitle: "ANZSIC \(code)", body: Self.body(events), link: SiteLink.industry(code).appURL
            )
        }
        return true
    }

    func postNewFilings(_ filings: [MergerSummary], allowed: UNAuthorizationStatus) -> Bool {
        guard !filings.isEmpty, Self.canPost(allowed) else { return false }
        for m in filings.prefix(10) {
            post(
                id: "new-\(m.mergerId)", thread: "new", title: m.mergerName, subtitle: m.mergerId,
                body: Wording.newFiling(m), link: SiteLink.merger(m.mergerId).appURL
            )
        }
        return true
    }

    private func post(id: String, thread: String, title: String, subtitle: String, body: String, link: URL) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.subtitle = subtitle
        content.body = body
        content.sound = .default
        content.threadIdentifier = thread
        content.userInfo = ["link": link.absoluteString]
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { @Sendable _ in }
    }
}
