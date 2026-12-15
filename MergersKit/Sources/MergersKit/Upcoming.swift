import Foundation

/// The kinds of date the Coming up widget can leave out: the site's event types
/// (EVENT_TYPES in UpcomingEventsTimeline.jsx), grouped as their tiles are
/// coloured. A type the app doesn't know yet is `other`, which is always shown.
public enum EventKind: String, Sendable, CaseIterable, Codable, Identifiable {
    case determination, consultation, concerns, publicBenefit, hearing, other

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .determination: "Determinations due"
        case .consultation: "Consultation responses due"
        case .concerns: "Notices of competition concerns"
        case .publicBenefit: "Public benefit assessments"
        case .hearing: "Tribunal and court hearings"
        case .other: "Other dates"
        }
    }

    public var types: [String] {
        switch self {
        case .determination: ["determination_due"]
        case .consultation: ["consultation_due"]
        case .concerns: ["notice_of_competition_concerns"]
        case .publicBenefit: ["public_benefit_assessment", "public_benefit_response_due"]
        case .hearing: ["tribunal_hearing", "federal_court_hearing"]
        case .other: []
        }
    }

    /// The kinds there's a choice about.
    public static let choices: [EventKind] = allCases.filter { $0 != .other }

    public static func of(_ type: String?) -> EventKind {
        allCases.first { k in type.map(k.types.contains) ?? false } ?? .other
    }
}

/// A Coming up list's settings. Kinds are kept by what's hidden, so a new kind shows.
public struct UpcomingConfig: Sendable, Hashable {
    public var followedOnly: Bool = false
    public var hidden: Set<EventKind> = []

    public init(followedOnly: Bool = false, hidden: Set<EventKind> = []) {
        self.followedOnly = followedOnly
        self.hidden = hidden
    }

    /// What the widget says under its title: only that it's keeping to the followed mergers.
    public var summary: String? { followedOnly ? "Mergers you follow" : nil }
}

public enum Upcoming {
    /// As many dates as a widget holds.
    public static let max = 40

    /// The day an event is listed under: a hearing already under way counts as today.
    public static func day(_ e: UpcomingEvent) -> CivilDate? {
        Dates.day(e.date).map { Swift.max($0, Dates.today()) }
    }

    /// What `config` shows of the site's upcoming events, soonest first.
    public static func events(_ all: [UpcomingEvent], config: UpcomingConfig, followed: Set<String>, limit: Int = max) -> [UpcomingEvent] {
        Array(
            all.filter { e in
                guard let left = Dates.daysUntil(e.endDate ?? e.date) else { return false }
                return left >= 0 && !config.hidden.contains(EventKind.of(e.type)) && (!config.followedOnly || followed.contains(e.mergerId))
            }
            .sorted { ($0.date ?? "") < ($1.date ?? "") }
            .prefix(limit)
        )
    }

    /// The dashboard's Coming up: the next fortnight, a hearing under way included.
    public static func soon(_ all: [UpcomingEvent], days: Int = 14) -> [UpcomingEvent] {
        all.filter { e in
            guard let n = Dates.daysUntil(e.endDate ?? e.date) else { return false }
            return n >= 0 && (Dates.daysUntil(e.date) ?? 0) <= days
        }.sorted { ($0.date ?? "") < ($1.date ?? "") }
    }

    /// Events by the day they're listed under, in order.
    public static func byDay(_ events: [UpcomingEvent]) -> [(day: CivilDate?, events: [UpcomingEvent])] {
        var out: [(day: CivilDate?, events: [UpcomingEvent])] = []
        for e in events {
            let d = day(e)
            if !out.isEmpty, out[out.count - 1].day == d { out[out.count - 1].events.append(e) } else { out.append((d, [e])) }
        }
        return out
    }

    /// "Consultation responses due", or for one over days "Tribunal hearing · until 19 Nov".
    public static func detail(_ e: UpcomingEvent) -> String {
        let until = e.endDate.flatMap { end in Dates.day(end) != Dates.day(e.date) ? Dates.format(end, compact: true) : nil }
        let what = e.eventTypeDisplay ?? EventKind.of(e.type).label
        return until.map { "\(what) · until \($0)" } ?? what
    }

    /// "Today", "Tomorrow", or "Mon 9 Nov".
    public static func dayLabel(_ day: CivilDate?) -> String {
        guard let day else { return "Undated" }
        let today = Dates.today()
        if day == today { return "Today" }
        if day == today.adding(days: 1) { return "Tomorrow" }
        return Dates.weekdayShort(day)
    }

    /// "Today", "Yesterday", or "Monday 9 November", for the dashboard's days.
    public static func longDayLabel(_ day: CivilDate?) -> String {
        guard let day else { return "Undated" }
        switch Dates.today().days(until: day) {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        default: return Dates.weekdayLong(day)
        }
    }

    /// What a list says when it's empty.
    public static func emptyText(loaded: Bool, config: UpcomingConfig, followed: Set<String>) -> String {
        if !loaded { return "The dates will appear once the phone has been online." }
        if config.followedOnly && followed.isEmpty { return "You aren't following any mergers yet." }
        if config.followedOnly { return "Nothing coming up for the mergers you follow." }
        return "Nothing coming up."
    }
}
