import Foundation

/// Short labels for a notification, which shows a line or two. A followed
/// merger's events carry the ACCC register's own document titles ("Phase 1 -
/// initial assessment determination: Approved", "Timeline extended by 15
/// business days – following request by parties"), so this maps the common
/// shapes to a few words and leaves the rest as they are. The full title
/// still shows in the Following inbox.
public enum Wording {
    private static func match(_ pattern: String, _ s: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            let r = m.range(at: i)
            return r.location == NSNotFound ? "" : ns.substring(with: r)
        }
    }

    private static func has(_ s: String, _ part: String) -> Bool { s.range(of: part, options: .caseInsensitive) != nil }

    public static func short(_ title: String) -> String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let m = match(#"determination:\s*(.+)$"#, t) {
            let outcome = m[1].trimmingCharacters(in: .whitespaces)
            let stage = has(t, "waiver") ? "Waiver"
                : has(t, "public benefit") ? "Public benefit"
                : has(t, "phase 2") ? "Phase 2"
                : has(t, "phase 1") ? "Phase 1"
                : "Determination"
            return "\(stage): \(outcome)"
        }
        if let m = match(#"^timeline extended by (\d+) business days?"#, t) { return "Extended by \(m[1]) business days" }
        if let m = match(#"^(Tribunal appeal|Federal Court)\s*[–-]\s*(.+)$"#, t) {
            let place = m[1].lowercased().hasPrefix("tribunal") ? "Tribunal" : "Federal Court"
            return "\(place): \(m[2].trimmingCharacters(in: .whitespaces))"
        }
        if t.caseInsensitiveCompare("Merger notified to ACCC") == .orderedSame { return "Merger notified" }
        if has(t, "extend the phase 1 determination period") { return "Timeline extended" }
        if has(t, "acquisition to be put into effect") { return "Time to complete extended" }
        if has(t, "ceased"), has(t, "consideration") { return "Assessment ceased" }
        if match(#"not (to )?have an effective notification date"#, t) != nil { return "Notification incomplete" }
        if match(#"effective notification date is"#, t) != nil { return "Notification now effective" }
        if has(t, "summary of reasons") { return "Summary of reasons" }
        if has(t, "statement of reasons") { return "Statement of reasons" }
        if has(t, "accepted s87b undertaking") { return "Undertaking accepted" }
        // Questionnaire before remedy: "Remedy Offer Questionnaire" asks about an offer already notified.
        if match(#"questionn?aire|quesionnaire"#, t) != nil {
            if has(t, "remedy") { return "Remedy questionnaire" }
            if has(t, "public benefit") { return "Public benefit questionnaire" }
            return "Questionnaire released"
        }
        if has(t, "draft s87b undertaking") { return "Draft undertaking" }
        if has(t, "remedy offer") { return "Remedy offered" }
        if has(t, "phase 2 review") || has(t, "phase 2 notice") { return "Referred to Phase 2" }
        if has(t, "notice of competition concerns") { return "Notice of competition concerns" }
        if match(#"phase 1 consul?t?ation"#, t) != nil { return "Phase 1 consultation" }
        return t
    }

    /// A new filing's line. A waiver application only reaches the register once
    /// it has been decided, so it says how: "Waiver approved". A merger is just
    /// "New merger notified".
    public static func newFiling(_ m: MergerSummary) -> String {
        m.isWaiver ? (m.outcomeInput.phaseStatus ?? "Waiver application") : "New merger notified"
    }

    /// A line for one event in the Following inbox: the register's full title,
    /// "Determination due 12 Dec", or for a followed industry "New merger filed · Retail Trade".
    public static func line(_ e: TrackedEvent) -> String {
        if let code = e.industryCode { return "\(e.title) · \(e.industryName ?? code)" }
        return e.upcoming ? due(e) : e.title
    }

    /// The same event in a notification: "Phase 1: Approved", "Determination
    /// due 12 Dec", or for a followed industry "Phase 1 approved: Coles – Kalgoorlie".
    public static func short(_ e: TrackedEvent) -> String {
        e.short ?? (e.upcoming ? due(e) : short(e.title))
    }

    static func due(_ e: TrackedEvent) -> String {
        if Dates.underWay(e.date, e.endDate) { return "\(e.title) until \(Dates.format(e.endDate, compact: true) ?? "")" }
        return "\(e.title) \(Dates.format(e.date, compact: true) ?? "")".trimmingCharacters(in: .whitespaces)
    }

    /// What happened, newest first, then what's due, soonest first.
    public static func ordered(_ events: [TrackedEvent]) -> [TrackedEvent] {
        let happened = events.filter { !$0.upcoming }.sorted { ($0.date ?? "") > ($1.date ?? "") }
        let due = events.filter(\.upcoming).sorted { ($0.date ?? "") < ($1.date ?? "") }
        return happened + due
    }
}
