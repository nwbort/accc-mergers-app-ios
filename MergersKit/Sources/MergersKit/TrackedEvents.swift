import Foundation

/// One thing that happened (or is due) on a followed merger: a row in the
/// Following inbox and, the first time it is seen, a notification.
public struct TrackedEvent: Sendable, Hashable, Identifiable {
    public var key: String
    public var mergerId: String
    public var mergerName: String
    public var date: String?
    public var title: String
    public var upcoming: Bool
    public var documentUrl: String?
    public var documentUrlGh: String?
    /// Set on a filing or determination surfaced by a followed industry, rather than a followed merger.
    public var industryCode: String?
    public var industryName: String?
    /// A notification's wording when the app writes its own (a followed industry's lines); not part of the key.
    public var short: String?
    /// The last day of something spread over days (a Tribunal hearing); not part of the key.
    public var endDate: String?
    /// Keys this event may already have been seen or notified under: its key at
    /// each date it carried before the ACCC re-uploaded its document and the
    /// site re-dated it. The same document, so not news.
    public var previousKeys: [String] = []

    public var id: String { key }

    public init(
        key: String, mergerId: String, mergerName: String, date: String?, title: String, upcoming: Bool,
        documentUrl: String? = nil, documentUrlGh: String? = nil, industryCode: String? = nil, industryName: String? = nil,
        short: String? = nil, endDate: String? = nil, previousKeys: [String] = []
    ) {
        self.key = key
        self.mergerId = mergerId
        self.mergerName = mergerName
        self.date = date
        self.title = title
        self.upcoming = upcoming
        self.documentUrl = documentUrl
        self.documentUrlGh = documentUrlGh
        self.industryCode = industryCode
        self.industryName = industryName
        self.short = short
        self.endDate = endDate
        self.previousKeys = previousKeys
    }
}

/// The tracking rules from the site's TrackingContext.jsx, as pure functions so
/// the background check and the screen can't drift apart, and so they can be
/// tested without a phone. A port of the Android app's TrackedEvents.kt.
public enum TrackedEvents {
    /// Relationships where the followed merger is the earlier matter and its
    /// related merger the newer re-filed one. Following a declined waiver also
    /// follows the notification it was re-filed as; following the re-filing
    /// doesn't pull in the matter it superseded.
    public static let forwardRefile: Set<String> = ["refiled_as", "suspended_refiled_as"]

    /// An event's identity, the same string the site uses: merger, date and
    /// title, except that a Tribunal document is keyed by its link, since its
    /// title gains a hand-written comment after followers have been told.
    public static func key(_ mergerId: String, _ date: String?, _ title: String, appealDocUrl: String? = nil) -> String {
        if let appealDocUrl { return "\(mergerId)_\(date ?? "null")_appeal_\(appealDocUrl)" }
        return "\(mergerId)_\(date ?? "null")_\(title)"
    }

    /// Everything on a merger worth telling a follower: its timeline, then what's due.
    public static func of(_ m: MergerDetail) -> [TrackedEvent] { timeline(m) + upcoming(m) }

    public static func timeline(_ m: MergerDetail) -> [TrackedEvent] {
        m.events.map { e in
            let appealDoc = e.isAppeal ? (e.url ?? e.urlGh) : nil
            return TrackedEvent(
                key: key(m.mergerId, e.date, e.label, appealDocUrl: appealDoc),
                mergerId: m.mergerId,
                mergerName: m.mergerName,
                date: e.date,
                title: e.label,
                upcoming: false,
                documentUrl: e.url,
                documentUrlGh: e.urlGh,
                previousKeys: appealDoc != nil ? [] : e.previousDates.map { key(m.mergerId, $0, e.label) }
            )
        }
    }

    /// Deadlines still ahead, derived from the detail file as the site does
    /// (rather than from upcoming-events.json, whose 60-day window would hide a
    /// phase 2 determination months out). A deadline that moves gets a new key,
    /// so an extension is news too.
    public static func upcoming(_ m: MergerDetail) -> [TrackedEvent] {
        var out: [TrackedEvent] = []
        func add(_ date: String?, _ title: String) {
            guard let days = Dates.daysUntil(date), days >= 0 else { return }
            out.append(TrackedEvent(key: key(m.mergerId, date, title), mergerId: m.mergerId, mergerName: m.mergerName, date: date, title: title, upcoming: true))
        }

        // A Tribunal hearing on a live appeal: the matter is already decided, so
        // this comes before the "already determined" guard below. A hearing over
        // several days stays until its last day has passed.
        if m.underAppeal, let appeal = m.appeal, let hearing = appeal.hearingDate {
            let end = appeal.hearingEndDate.flatMap { $0 > hearing ? $0 : nil }
            if (Dates.daysUntil(end ?? hearing) ?? -1) >= 0 {
                out.append(TrackedEvent(
                    key: key(m.mergerId, hearing, "Tribunal hearing"), mergerId: m.mergerId, mergerName: m.mergerName,
                    date: hearing, title: "Tribunal hearing", upcoming: true, endDate: end
                ))
            }
        }
        if m.underJudicialReview {
            for review in m.judicialReviews where review.status != "concluded" {
                for listing in review.listings where listing.hearing && listing.date != nil {
                    if (Dates.daysUntil(listing.date) ?? -1) > 0 { add(listing.date, "Federal Court hearing") }
                }
            }
        }

        // The register sometimes publishes the outcome before the publication
        // date is scraped, so either one means there's nothing left due.
        if m.determinationPublicationDate != nil || m.acccDetermination != nil { return out }
        if m.isWaiver { return out }
        if m.status == Status.assessmentSuspended || m.status == Status.assessmentCeased { return out }

        add(m.endOfDeterminationPeriod, m.publicBenefitInProgress ? "Public benefit determination due" : "Determination due")
        add(m.consultationResponseDueDate, "Consultation responses due")
        add(m.publicBenefitAssessmentDate, "Public benefit assessment")
        add(m.publicBenefitResponseDate, "Public benefit responses due")
        add(m.competitionConcernsNoticeDate, "Notice of competition concerns")
        return out
    }

    public static let industryNewMerger = "New merger filed"
    public static let industryDetermination = "Determination published"

    /// What a followed industry flags: each merger filed in it, and each
    /// determination published. Keyed as the site keys them, scoped to the
    /// industry ("ind_{code}_…"), so the same merger under two followed
    /// industries, or followed itself as well, stays distinct.
    ///
    /// A waiver application only reaches the register once it has been
    /// decided, so a decided waiver is flagged once, by its outcome, not as a
    /// new filing as well.
    public static func industry(_ node: IndustryNode) -> [TrackedEvent] {
        node.mergers.flatMap { m -> [TrackedEvent] in
            let decidedWaiver = m.isWaiver && m.determinationDate != nil
            let items: [(String, String)] = [
                decidedWaiver ? nil : m.notificationDate.map { (industryNewMerger, $0) },
                m.determinationDate.map { (industryDetermination, $0) },
            ].compactMap { $0 }
            return items.map { title, date in
                TrackedEvent(
                    key: "ind_\(node.code)_\(key(m.mergerId, date, title))",
                    mergerId: m.mergerId,
                    mergerName: m.mergerName,
                    date: date,
                    title: title,
                    upcoming: false,
                    industryCode: node.code,
                    industryName: node.name,
                    short: "\(industryLabel(m, title)): \(m.mergerName)"
                )
            }
        }
    }

    /// "New merger", "New waiver", "Phase 1 approved", "Waiver not approved", "Phase 2 approved with conditions".
    static func industryLabel(_ m: IndustryMerger, _ title: String) -> String {
        if title == industryNewMerger { return m.isWaiver ? "New waiver" : "New merger" }
        let stage = m.phase ?? (m.isWaiver ? "Waiver" : "Determination")
        guard let outcome = m.determination?.lowercased() else { return "\(stage) determined" }
        return "\(stage) \(outcome)" + (m.hasConditions && outcome == "approved" ? " with conditions" : "")
    }

    /// The newer matter a followed merger was re-filed as.
    public static func forwardRefile(_ m: MergerDetail) -> String? {
        guard let r = m.relatedMerger, let rel = r.relationship, forwardRefile.contains(rel) else { return nil }
        return r.mergerId
    }

    /// An industry line's key without the industry, so the same filing under two industries matches.
    static func sameNews(_ e: TrackedEvent) -> String {
        guard let code = e.industryCode else { return e.key }
        let prefix = "ind_\(code)_"
        return e.key.hasPrefix(prefix) ? String(e.key.dropFirst(prefix.count)) : e.key
    }

    static func distinct(_ events: [TrackedEvent], by key: (TrackedEvent) -> String) -> [TrackedEvent] {
        var seen: Set<String> = []
        return events.filter { seen.insert(key($0)).inserted }
    }

    /// What to notify of `fresh`: each piece of news once. A followed
    /// industry's line about a merger that's followed itself is left out,
    /// since the merger's own notification says the same, and a merger under
    /// two followed industries is told about in the first.
    public static func toNotify(_ fresh: [TrackedEvent], followed: Set<String>) -> [TrackedEvent] {
        distinct(fresh.filter { $0.industryCode == nil || !followed.contains($0.mergerId) }, by: sameNews)
    }

    /// What the Following inbox lists of `events`: what's followed, each piece of news once, as in `toNotify`.
    public static func inbox(_ events: [TrackedEvent], _ state: TrackingState) -> [TrackedEvent] {
        distinct(events.filter { e in
            if let code = e.industryCode { return state.isIndustryTracked(code) && !state.isTracked(e.mergerId) }
            return state.isTracked(e.mergerId)
        }, by: sameNews)
    }

    /// The keys to mark seen, and those to mark notified, for events already
    /// seen or notified under one of their previous keys. As the site's `getLegacyEventKeys`.
    public static func carriedOver(_ events: [TrackedEvent], seen: Set<String>, notified: Set<String>) -> (seen: [String], notified: [String]) {
        let moved = events.filter { !$0.previousKeys.isEmpty && !notified.contains($0.key) }
        return (
            moved.filter { $0.previousKeys.contains(where: seen.contains) }.map(\.key),
            moved.filter { $0.previousKeys.contains(where: notified.contains) }.map(\.key)
        )
    }

    /// Newest first, and each event once.
    public static func inboxOrder(_ events: [TrackedEvent]) -> [TrackedEvent] {
        distinct(events, by: \.key).sorted { ($0.date ?? "") > ($1.date ?? "") }
    }
}
