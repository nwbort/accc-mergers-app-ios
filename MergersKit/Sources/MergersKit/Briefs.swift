import Foundation

/// Spoken answers and plain-text briefs for Siri, Shortcuts, Apple Intelligence
/// and cross-app sharing (`Transferable`). Pure Foundation so MergersKit tests
/// check them on Linux as well as iOS.
public enum Briefs {
    /// Formats a business-days figure as the dashboard does: "18" or "18.5".
    public static func businessDays(_ v: Double) -> String {
        v.rounded() == v ? "\(Int(v))" : String(format: "%.1f", v)
    }

    // MARK: - Mergers

    /// Renders ACCC determination reasons as clean plain text.
    public static func reasonsText(_ blocks: [Reasons.Block]) -> String {
        blocks.map { block in
            switch block {
            case let .heading(text):
                return text
            case let .paragraph(text, number):
                return number.map { "\($0) \(text)" } ?? text
            case let .bullets(items):
                return items.map { item in
                    let sub = item.children.map { "  - \($0)" }.joined(separator: "\n")
                    return sub.isEmpty ? "- \(item.text)" : "- \(item.text)\n\(sub)"
                }.joined(separator: "\n")
            case let .lettered(items):
                return items.map { "\($0.letter) \($0.text)" }.joined(separator: "\n")
            }
        }.joined(separator: "\n\n")
    }

    /// The newest determination's reasons on a merger, if any.
    public static func latestReasons(_ m: MergerDetail) -> [Reasons.Block] {
        m.events
            .sorted { ($0.date ?? "") > ($1.date ?? "") }
            .lazy
            .map(Reasons.forEvent)
            .first { !$0.isEmpty } ?? []
    }

    /// A crisp spoken status summary for Siri (1–3 sentences).
    public static func mergerStatusSpoken(_ m: MergerDetail, following: Bool) -> String {
        var sentences: [String] = []
        let status = m.outcomeInput.phaseStatus ?? m.outcomeInput.outcomeText ?? m.status ?? "Status unknown"
        sentences.append("\(m.mergerName) (\(m.mergerId)) is \(status).")

        if let determined = Dates.format(m.determinationPublicationDate) {
            sentences.append("Determined on \(determined).")
        } else if let next = TrackedEvents.upcoming(m).first {
            let when = Dates.span(next.date, next.endDate) ?? Dates.format(next.date)
            if let when {
                sentences.append("Next date: \(next.title) on \(when).")
            }
        } else if let due = Dates.format(m.endOfDeterminationPeriod), m.status != Status.assessmentCeased {
            sentences.append("Determination due \(due).")
        } else if let notified = Dates.format(m.effectiveNotificationDatetime) {
            sentences.append("\(m.isWaiver ? "Applied" : "Notified") on \(notified).")
        }

        if following {
            sentences.append("You are following this merger.")
        }
        return sentences.joined(separator: " ")
    }

    /// A structured, AI- and Shortcuts-ready plain-text brief for a merger.
    public static func mergerBrief(_ m: MergerDetail, following: Bool) -> String {
        var sections: [String] = []

        var header = ["\(m.mergerName) (\(m.mergerId))"]
        if let phaseStatus = m.outcomeInput.phaseStatus { header.append("Status: \(phaseStatus)") }
        if let stage = m.stage { header.append("Stage: \(stage)") }
        header.append("Following: \(following ? "Yes" : "No")")
        header.append("URL: \(mergerPageURL(m.mergerId))")
        if let acccURL = m.url, !acccURL.isEmpty { header.append("ACCC register: \(acccURL)") }
        sections.append(header.joined(separator: "\n"))

        var dates: [String] = []
        if let d = Dates.format(m.effectiveNotificationDatetime) {
            dates.append("\(m.isWaiver ? "Applied" : "Notified"): \(d)")
        }
        if let d = Dates.format(m.determinationPublicationDate) {
            dates.append("Determined: \(d)")
        } else if let d = Dates.format(m.endOfDeterminationPeriod), m.status != Status.assessmentCeased {
            dates.append("Determination due: \(d)")
        }
        if (Dates.daysUntil(m.consultationResponseDueDate) ?? -1) >= 0, let d = Dates.format(m.consultationResponseDueDate) {
            dates.append("Consultation responses due: \(d)")
        }
        if m.acccDetermination == nil, !m.isWaiver, let e = m.phase1Estimate, let days = e.expectedBusinessDays {
            let range = e.rangeBusinessDays.count == 2 ? " (\(e.rangeBusinessDays[0])–\(e.rangeBusinessDays[1]))" : ""
            dates.append("Typical Phase 1: \(days) business days\(range)")
        }
        if let d = Dates.format(m.ceasedDate) { dates.append("Ceased: \(d)") }
        if !dates.isEmpty { sections.append("Key dates\n" + dates.joined(separator: "\n")) }

        let upcoming = TrackedEvents.upcoming(m)
        if !upcoming.isEmpty {
            let lines = upcoming.map { e in
                let when = Dates.span(e.date, e.endDate) ?? Dates.format(e.date) ?? "TBC"
                return "- \(e.title): \(when)"
            }
            sections.append("Coming up\n" + lines.joined(separator: "\n"))
        }

        let acquirers = m.acquirers.displayNames()
        let targets = m.targets.displayNames()
        let others = m.otherParties.displayNames()
        var parties: [String] = []
        if !acquirers.isEmpty { parties.append("Acquirers: \(acquirers.joined(separator: ", "))") }
        if !targets.isEmpty { parties.append("Targets: \(targets.joined(separator: ", "))") }
        if !others.isEmpty { parties.append("Other parties: \(others.joined(separator: ", "))") }
        if !parties.isEmpty { sections.append("Parties\n" + parties.joined(separator: "\n")) }

        if !m.anzsicCodes.isEmpty {
            let industries = m.anzsicCodes.map { "\($0.name) (\($0.code))" }.joined(separator: ", ")
            sections.append("Industries: \(industries)")
        }

        if let desc = m.mergerDescription?.trimmingCharacters(in: .whitespacesAndNewlines), !desc.isEmpty {
            sections.append("About the acquisition\n\(desc)")
        }

        let reasons = latestReasons(m)
        if !reasons.isEmpty {
            sections.append("Why the ACCC decided\n\(reasonsText(reasons))")
        }

        let timeline = m.events.sorted { ($0.date ?? "") > ($1.date ?? "") }.prefix(8)
        if !timeline.isEmpty {
            let lines = timeline.map { e in
                let d = Dates.format(e.date) ?? "Undated"
                return "- \(d): \(e.label)"
            }
            sections.append("Recent timeline\n" + lines.joined(separator: "\n"))
        }

        return sections.joined(separator: "\n\n")
    }

    /// Concise plain-text summary for a `MergerSummary` (for `Transferable` / Spotlight).
    public static func mergerSummaryText(_ m: MergerSummary, following: Bool = false) -> String {
        var lines = ["\(m.mergerName) (\(m.mergerId))"]
        if let phaseStatus = m.outcomeInput.phaseStatus { lines.append("Status: \(phaseStatus)") }
        let acquirers = m.acquirers.displayNames()
        let targets = m.targets.displayNames()
        if !acquirers.isEmpty { lines.append("Acquirers: \(acquirers.joined(separator: ", "))") }
        if !targets.isEmpty { lines.append("Targets: \(targets.joined(separator: ", "))") }
        if let d = Dates.format(m.determinationPublicationDate) {
            lines.append("Determined: \(d)")
        } else if let d = Dates.format(m.endOfDeterminationPeriod), m.status != Status.assessmentCeased {
            lines.append("Determination due: \(d)")
        }
        if let d = Dates.format(m.effectiveNotificationDatetime) {
            lines.append("\(m.isWaiver ? "Applied" : "Notified"): \(d)")
        }
        if following { lines.append("Following: Yes") }
        lines.append(mergerPageURL(m.mergerId))
        return lines.joined(separator: "\n")
    }

    // MARK: - Upcoming deadlines

    /// Upcoming events filtered by follow status, time horizon (days), and optional kind.
    public static func upcomingEvents(
        _ all: [UpcomingEvent],
        followedOnly: Bool,
        followed: Set<String>,
        days: Int? = nil,
        kind: EventKind? = nil,
        limit: Int = Upcoming.max
    ) -> [UpcomingEvent] {
        let hidden: Set<EventKind> = if let kind {
            Set(EventKind.allCases.filter { $0 != kind })
        } else {
            []
        }
        let filtered = Upcoming.events(
            all,
            config: UpcomingConfig(followedOnly: followedOnly, hidden: hidden),
            followed: followed,
            limit: all.count
        )
        let bounded = if let days {
            filtered.filter { (Dates.daysUntil($0.date) ?? 0) <= days }
        } else {
            filtered
        }
        return Array(bounded.prefix(limit))
    }

    public static func upcomingSpoken(_ events: [UpcomingEvent], followedOnly: Bool, days: Int?) -> String {
        if events.isEmpty {
            let scope = followedOnly ? "for mergers you follow" : "on the merger register"
            if let days {
                return "Nothing is coming up \(scope) in the next \(days) days."
            }
            return "Nothing is coming up \(scope)."
        }
        let count = events.count
        let noun = count == 1 ? "date" : "dates"
        let scope = followedOnly ? "for mergers you follow" : "on the register"
        let highlights = events.prefix(3).map { e in
            let when = Upcoming.dayLabel(Upcoming.day(e))
            return "\(e.mergerName) (\(Upcoming.detail(e)), \(when))"
        }.joined(separator: "; ")
        let extra = count > 3 ? " and \(count - 3) more" : ""
        return "There \(count == 1 ? "is" : "are") \(count) upcoming \(noun) \(scope): \(highlights)\(extra)."
    }

    // MARK: - Weekly digest

    public static func digestSpoken(_ d: Digest) -> String {
        let headline = Digests.headline(d)
        if let period = Digests.period(d) {
            return "For \(period): \(headline)."
        }
        return "\(headline)."
    }

    public static func digestBrief(_ d: Digest) -> String {
        var sections: [String] = []
        let title = Digests.period(d).map { "ACCC Mergers Weekly Digest (\($0))" } ?? "ACCC Mergers Weekly Digest"
        sections.append("\(title)\n\(Digests.headline(d))\n\(digestPageURL)")

        for entry in Digests.sections(d) {
            var lines = ["\(entry.section.title) (\(entry.mergers.count))"]
            for m in entry.mergers {
                let row = Digests.row(entry.section, m)
                let facts = ([m.mergerId] + row.facts).joined(separator: " · ")
                lines.append("- \(m.mergerName) (\(facts))")
            }
            sections.append(lines.joined(separator: "\n"))
        }
        return sections.joined(separator: "\n\n")
    }

    // MARK: - Register stats & decision times

    public static func statsSpoken(_ stats: Stats, window: StatusWindow?) -> String {
        let active = stats.byStatus[Status.underAssessment] ?? 0
        var parts = [
            "\(active) \(active == 1 ? "merger is" : "mergers are") currently under assessment, out of \(stats.totalMergers) notified and \(stats.totalWaivers) waivers.",
        ]
        if let window {
            var timings: [String] = []
            if let m = window.notifications.median {
                timings.append("Phase 1 notifications at \(businessDays(m)) business days")
            }
            if let m = window.waivers.median {
                timings.append("waivers at \(businessDays(m)) business days")
            }
            if !timings.isEmpty {
                parts.append("Over the last \(window.days) days, median decision times are \(timings.joined(separator: " and ")).")
            }
        }
        return parts.joined(separator: " ")
    }

    public static func statsBrief(_ stats: Stats, window: StatusWindow?) -> String {
        let active = stats.byStatus[Status.underAssessment] ?? 0
        var lines = [
            "ACCC Merger Register Summary",
            "Under assessment: \(active)",
            "Total notified: \(stats.totalMergers)",
            "Total waivers: \(stats.totalWaivers)",
        ]
        if let window {
            lines.append("")
            lines.append("Decision times (last \(window.days) days)")
            if let m = window.notifications.median {
                var line = "Phase 1 notification median: \(businessDays(m)) business days"
                if let p90 = window.notifications.p90 { line += " (90% within \(p90))" }
                lines.append(line)
            }
            if let m = window.waivers.median {
                var line = "Waiver median: \(businessDays(m)) business days"
                if let p90 = window.waivers.p90 { line += " (90% within \(p90))" }
                lines.append(line)
            }
        }
        lines.append("")
        lines.append(site)
        return lines.joined(separator: "\n")
    }

    // MARK: - Recent register activity

    public static func recentActivitySpoken(_ events: [RecentEvent]) -> String {
        let notable = RecentEventDays.of(events).flatMap(\.events)
        guard !notable.isEmpty else {
            return "There are no notable events on the ACCC merger register in the last two weeks."
        }
        let highlights = notable.prefix(3).map { e in
            let type = RecentEventType.of(e.type).label
            let date = Dates.format(e.date, compact: true)
            return date.map { "\(e.mergerName) — \(type) (\($0))" } ?? "\(e.mergerName) — \(type)"
        }.joined(separator: "; ")
        let extra = notable.count > 3 ? " and \(notable.count - 3) more" : ""
        return "\(notable.count) recent register \(notable.count == 1 ? "event" : "events"): \(highlights)\(extra)."
    }

    // MARK: - Followed updates

    public static func followedUpdatesSpoken(
        unread: [TrackedEvent],
        upcoming: [TrackedEvent],
        trackedCount: Int,
        industryCount: Int
    ) -> String {
        if trackedCount == 0 && industryCount == 0 {
            return "You are not following any mergers or industries yet."
        }
        var parts: [String] = []
        if unread.isEmpty {
            parts.append("No new updates across your followed mergers and industries.")
        } else {
            let count = unread.count
            let highlights = unread.prefix(3).map { "\($0.mergerName): \(Wording.short($0))" }.joined(separator: "; ")
            let extra = count > 3 ? " and \(count - 3) more" : ""
            parts.append("\(count) new \(count == 1 ? "update" : "updates"): \(highlights)\(extra).")
        }
        if let next = upcoming.first {
            let when = Dates.upcoming(next.date, next.endDate) ?? Dates.format(next.date, compact: true) ?? ""
            parts.append("Next coming up: \(next.mergerName) — \(next.title)\(when.isEmpty ? "" : " \(when)").")
        }
        return parts.joined(separator: " ")
    }
}
